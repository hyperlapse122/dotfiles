#!/usr/bin/env bash
# Structural policy, event truth table, concurrency groups, and workflow
# mutation tests.
set -euo pipefail
python3 - "$@" <<'PY'
import copy
import itertools
import json
from pathlib import Path
import re
import subprocess
import sys
import os
import tempfile
import yaml

workflow = yaml.safe_load(Path(sys.argv[1]).read_text())
heavy = {"host-checks", "hosts", "build", "build-darwin", "vm-check-names", "vm-checks"}
light = {"flake-check", "check-shard-names", "check-shards"}

def policy(w):
    triggers = w.get("on", w.get(True))
    assert triggers["push"]["branches"] == ["main"]
    assert "workflow_dispatch" in triggers
    # Adding a label starts no run, and no gate reads a label.
    assert set(triggers["pull_request"]["types"]) == {"opened", "synchronize", "reopened"}
    gates = [w["concurrency"]["group"]] + [job.get("if", "") for job in w["jobs"].values()]
    for gate in gates:
        assert "labeled" not in gate and "full-ci" not in gate, gate
    jobs = w["jobs"]
    assert "build-linux" not in jobs
    assert "needs" not in jobs["fmt"]
    for name in heavy | light | {"markdown-lint"}:
        needs = jobs[name]["needs"]
        assert "changes" in ([needs] if isinstance(needs, str) else needs), name
    for consumer, producer, output, key in [
        ("build", "hosts", "targets", "target"),
        ("build-darwin", "hosts", "darwin_targets", "target"),
        ("check-shards", "check-shard-names", "names", "name"),
        ("vm-checks", "vm-check-names", "names", "name"),
    ]:
        assert producer in jobs[consumer]["needs"]
        assert jobs[consumer]["strategy"]["matrix"][key] == "${{ fromJSON(needs." + producer + ".outputs." + output + ") }}"
    for name in ["check-shard-names", "vm-check-names"]:
        script = "\n".join(s.get("run", "") for s in jobs[name]["steps"])
        assert 'if [ "$names" = "[]" ]; then' in script and "exit 1" in script
    shard_script = "\n".join(s.get("run", "") for s in jobs["check-shard-names"]["steps"])
    assert 'builtins.filter (n: builtins.match "light-.*" n != null)' in shard_script
    assert jobs["build-darwin"]["runs-on"] == "macos-26"
    # A future closure job must join the heavy set so the truth table gates it.
    for name, job in jobs.items():
        script = "\n".join(s.get("run", "") for s in job["steps"])
        if re.search(r"checkShards\.hosts|nixosConfigurations|darwinConfigurations|vmChecks", script):
            assert name in heavy, name

def evaluate(condition, ctx):
    """Evaluate a GitHub Actions expression over a flat context."""
    expression = condition.replace("!cancelled()", "True")
    for name in ["github.event.action", "github.event_name",
                 "github.workflow", "github.ref", "github.run_id",
                 "needs.changes.result", "needs.changes.outputs.docs_only"]:
        expression = expression.replace(name, repr(ctx[name]))
    expression = expression.replace("&&", " and ").replace("||", " or ")
    assert "!" not in expression.replace("!=", ""), expression
    scope = {"format": lambda template, *args: template.format(*args)}
    return eval(expression, {"__builtins__": {}}, scope)

def interpolate(template, ctx):
    return re.sub(r"\$\{\{(.*?)\}\}", lambda m: str(evaluate(m[1].strip(), ctx)), template)

def context(event, action="", result="skipped", docs="", ref="refs/pull/7/merge", run_id="1"):
    return {
        "github.event_name": event, "github.event.action": action,
        "needs.changes.result": result, "needs.changes.outputs.docs_only": docs,
        "github.workflow": "Nix", "github.ref": ref, "github.run_id": run_id,
    }

def runs(job, ctx):
    return evaluate(job["if"], ctx) if "if" in job else True

def behavior(w):
    jobs = w["jobs"]
    cases = [("push", ""), ("workflow_dispatch", "")] + [
        ("pull_request", a) for a in ["opened", "synchronize", "reopened"]]
    for (event, action), result, docs in itertools.product(
            cases, ["success", "failure", "skipped"], ["true", "false", ""]):
        ctx = context(event, action, result, docs)
        pr = event == "pull_request"
        # Only a classifier that succeeded and said docs-only skips the Nix
        # jobs; the closure jobs run wherever the light jobs do.
        docs_skip = pr and result == "success" and docs == "true"
        want = {"changes": pr, "fmt": True, "agent-check": True, "markdown-lint": docs_skip}
        want.update({name: not docs_skip for name in light | heavy})
        assert set(jobs) == set(want), sorted(set(jobs) ^ set(want))
        for name, expected in want.items():
            assert runs(jobs[name], ctx) == expected, (name, event, action, result, docs)

    concurrency = w["concurrency"]
    assert concurrency["cancel-in-progress"] is True
    group = lambda **kw: interpolate(concurrency["group"], context(**kw))
    # A push replaces the previous head's run, closure jobs included.
    pr_groups = {group(event="pull_request", action=a, run_id=r)
                 for a in ["opened", "synchronize", "reopened"] for r in ["1", "2"]}
    assert len(pr_groups) == 1, pr_groups
    assert group(event="push", ref="refs/heads/main") == "Nix-refs/heads/main"
    assert group(event="push", ref="refs/heads/main", run_id="9") == group(event="workflow_dispatch", ref="refs/heads/main")

policy(workflow)
behavior(workflow)

def mutate(edit):
    mutant = copy.deepcopy(workflow)
    edit(mutant)
    assert mutant != workflow, "mutation changed nothing"
    return mutant

def set_if(names, condition):
    def edit(w):
        for name in names:
            w["jobs"][name]["if"] = condition
    return edit

def set_key(path, value):
    def edit(w):
        node = w
        for key in path[:-1]:
            node = node[key]
        if value is None:
            del node[path[-1]]
        else:
            node[path[-1]] = value
    return edit

skip_pull_requests = "!cancelled() && github.event_name != 'pull_request'"
mutants = {
    "group per run": set_key(["concurrency", "group"], "${{ github.workflow }}-${{ github.ref }}-${{ github.run_id }}"),
    "no cancel-in-progress": set_key(["concurrency", "cancel-in-progress"], False),
    "closure jobs ignore docs-only": set_if(heavy, "!cancelled()"),
    "closure jobs skip when the classifier failed": set_if(heavy,
        "!cancelled() && (github.event_name != 'pull_request' || (needs.changes.result == 'success' && needs.changes.outputs.docs_only != 'true'))"),
    "light jobs ignore docs-only": set_if(light, "!cancelled()"),
    "markdown-lint on every pull request": set_if(["markdown-lint"], "!cancelled() && github.event_name == 'pull_request'"),
    "fmt skips pull requests": set_if(["fmt"], skip_pull_requests),
    "agent-check skips pull requests": set_if(["agent-check"], skip_pull_requests),
    "changes on push": set_if(["changes"], "github.event_name != 'workflow_dispatch'"),
}
# Each closure job that skips pull requests, as the label gate did, must fail.
for name in heavy:
    mutants["closure skips pull requests: " + name] = set_if([name], skip_pull_requests)
for label, edit in mutants.items():
    try:
        behavior(mutate(edit))
    except AssertionError:
        pass
    else:
        raise AssertionError("survived mutation: " + label)

for label, edit in {
    "label trigger": lambda w: w.get("on", w.get(True))["pull_request"]["types"].append("labeled"),
    "label gate": set_if(["build-darwin"], "github.event.label.name == 'full-ci'"),
}.items():
    try:
        policy(mutate(edit))
    except AssertionError:
        pass
    else:
        raise AssertionError("survived policy mutation: " + label)

mutant = copy.deepcopy(workflow)
for step in mutant["jobs"]["check-shard-names"]["steps"]:
    if "run" in step:
        step["run"] = step["run"].replace('builtins.filter (n: builtins.match "light-.*" n != null) (builtins.attrNames s)', 'builtins.attrNames s')
try:
    policy(mutant)
except AssertionError:
    pass
else:
    raise AssertionError("survived hosts shard in PR matrix")

# Evaluate the actual matrix producer with independent host/check fixtures.
jobs = workflow["jobs"]

# Execute the range selector and both consumers against real commit histories.
steps = {s.get("name"): s for s in jobs["agent-check"]["steps"]}
range_step = steps["Select committed range"]
registry_step = steps["Check registry dependencies"]
task_step = steps["Run project checks"]
assert task_step.get("if") == "!cancelled() && steps.range.outcome == 'success'"
assert not registry_step.get("continue-on-error", False)
with tempfile.TemporaryDirectory() as tmp, tempfile.TemporaryDirectory() as runner_temp:
    output = Path(runner_temp, "output")
    def git(*args):
        return subprocess.check_output(["git", "-c", "commit.gpgsign=false", "-C", tmp, *args], text=True).strip()

    git("init", "-q", "-b", "main")
    git("config", "user.name", "Workflow Test")
    git("config", "user.email", "workflow@example.invalid")
    Path(tmp, "package.json").write_text('{"dependencies":{"already-present":"1"}}\n')
    git("add", "package.json")
    git("commit", "-qm", "common base")
    common = git("rev-parse", "HEAD")
    git("commit", "-q", "--allow-empty", "-m", "target branch moved")
    pr_base = git("rev-parse", "HEAD")
    git("switch", "-q", "-c", "feature", common)
    git("commit", "-q", "--allow-empty", "-m", "previous push")
    before = git("rev-parse", "HEAD")
    git("commit", "-q", "--allow-empty", "-m", "first pushed commit")
    parent = git("rev-parse", "HEAD")
    Path(tmp, "sub").mkdir()
    Path(tmp, "sub/package.json").write_text('{"name":"fixture"}\n')
    git("add", "sub/package.json")
    git("commit", "-qm", "add another manifest")
    head = git("rev-parse", "HEAD")
    assert git("status", "--porcelain") == ""
    empty = subprocess.check_output(["git", "-C", tmp, "hash-object", "-t", "tree", "--stdin"],
                                    input="", text=True).strip()
    for event, push_before, checkout, base, selected in [
        ("pull_request", "", pr_base, common, head),
        ("push", before, head, before, head),
        ("push", "0" * 40, head, parent, head),
        ("workflow_dispatch", "", head, parent, head),
        ("workflow_dispatch", "", common, empty, common),
    ]:
        env = dict(os.environ, GITHUB_EVENT_NAME=event, PR_BASE=pr_base, PR_HEAD=head,
                   PUSH_BEFORE=push_before, HEAD_SHA=checkout, RUNNER_TEMP=runner_temp,
                   GITHUB_OUTPUT=str(output))
        output.write_text("")
        subprocess.run(["bash", "-eu", "-c", range_step["run"]], cwd=tmp, env=env, check=True)
        assert output.read_text().splitlines() == [f"base={base}", f"head={selected}"], event
        if base == parent:
            assert git("diff", "--name-only", base, selected) == "sub/package.json", event

    env.update(BASE=parent, HEAD_SHA=head, REGISTRY_POLICY="")
    recorder = r'''nix() {
        [[ $1 == develop && $2 == .#agent-check && $3 == -c && $4 == ./scripts/agent-check ]] || return 1
        if [[ $EXPECT_POLICY == yes ]]; then
            [[ $5 == --registry-policy && $6 == "$RUNNER_TEMP/"* && $(cat -- "$6") == '{}' ]] || return 1
            shift 6
        else
            [[ $5 == --range && ! -v REGISTRY_POLICY ]] || return 1
            shift 4
        fi
        printf '%s\n' "$@"
    }
    '''
    assert "REGISTRY_POLICY" in registry_step["env"] and "REGISTRY_POLICY" not in task_step["env"]
    for step, expect_policy in [(registry_step, "yes"), (task_step, "no")]:
        step_env = dict(env, EXPECT_POLICY=expect_policy)
        if expect_policy == "no":
            del step_env["REGISTRY_POLICY"]
        result = subprocess.run(["bash", "-eu", "-c", recorder + step["run"]],
                                cwd=tmp, env=step_env, check=True, capture_output=True, text=True)
        assert result.stdout.splitlines() == ["--range", parent, head], result.stdout

script = next(s["run"] for s in jobs["hosts"]["steps"] if s.get("id") == "list")
expr = re.search(r"lists=\$\(nix eval --impure --json --expr '(.*?)'\)", script, re.S)[1]
fixture = '{ nixosConfigurations = { north = {}; north-bootstrap = {}; }; darwinConfigurations = { mac = {}; mac-bootstrap = {}; }; checks.aarch64-darwin.sample = {}; }'
expr = expr.replace("builtins.getFlake (toString ./.)", fixture)
result = subprocess.run(["nix", "--extra-experimental-features", "nix-command", "eval", "--store", "dummy://", "--json", "--expr", expr], check=True, capture_output=True, text=True)
assert json.loads(result.stdout) == {"targets": ["north", "north-bootstrap"], "darwin_targets": ["darwinConfigurations.mac.system darwinConfigurations.mac-bootstrap.system", "checks.aarch64-darwin.sample"]}

# Execute the workflow build consumers with an argv recorder.
with tempfile.TemporaryDirectory() as tmp:
    Path(tmp, "checks.aarch64-darwin.expanded").touch()
    for name, target, expected in [
        ("build", "north-bootstrap", [".#nixosConfigurations.north-bootstrap.config.system.build.toplevel"]),
        ("build-darwin", "darwinConfigurations.mac.system darwinConfigurations.mac-bootstrap.system checks.aarch64-darwin.*",
         [".#darwinConfigurations.mac.system", ".#darwinConfigurations.mac-bootstrap.system", ".#checks.aarch64-darwin.*"]),
    ]:
        body = next(s["run"] for s in jobs[name]["steps"] if "nix build" in s.get("run", ""))
        record = Path(tmp, "args")
        env = dict(os.environ, TARGET=target, RECORD=str(record))
        recorder = 'nix() { printf "%s\\0" "$@" > "$RECORD"; }; export -f nix\n'
        subprocess.run(["bash", "-eu", "-c", recorder + body], env=env, cwd=tmp, check=True)
        args = record.read_bytes().decode().split("\0")[:-1]
        assert [a for a in args if a.startswith(".#")] == expected

print("check-workflow-docs-skip: all event, concurrency, matrix, and mutation assertions passed")
PY
