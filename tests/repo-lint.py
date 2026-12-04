"""Exercise scripts/repo-lint.py: every rule fails its bad fixture and passes its fixed twin.

usage: python3 repo-lint.py <repo-lint.py> <repository tree>
"""

import subprocess
import sys
import tempfile
from pathlib import Path

LINT = sys.argv[1]
TREE = sys.argv[2]


def lint(*args, stdin=None):
    return subprocess.run([sys.executable, "-I", LINT, *args], input=stdin, text=True, capture_output=True)


# rule -> (path, bad content, fixed content)
CASES = {
    "nix-file-name": ("modules/nixos/FooBar.nix", "{ }\n", None),
    "no-osconfig": ("home/h82/x.nix", "{ osConfig, ... }: { }\n", "{ config, ... }: { }\n"),
    "printf-grep-q": ("tests/x.nix", "if printf '%s' \"$v\" | grep -qF -- x; then\n",
                      "if grep -qF -- x <<<\"$v\"; then\n"),
    "ls-glob": ("tests/x.sh", "if ls out/*.json >/dev/null; then\n", "if compgen -G 'out/*.json' >/dev/null; then\n"),
    "bare-bang": ("tests/x.nix", "  ! grep -q bad file\n", "  if grep -q bad file; then exit 1; fi\n"),
    "md-link": ("docs/a.md", "See [b](b.md#top).\n", "See [b](b.md#top), `[c](c.md)`, and [web](https://x.invalid/).\n"),
}

failures = []
for rule, (path, bad, good) in CASES.items():
    for content, expect_fail in ((bad, True), (good, False)):
        if content is None:
            continue
        with tempfile.TemporaryDirectory() as root:
            target = Path(root, path)
            target.parent.mkdir(parents=True)
            target.write_text(content)
            if rule == "md-link" and not expect_fail:
                Path(root, "docs/b.md").write_text("# b\n")
            result = lint(root)
            hit = f"{path}:1: {rule}:" in result.stderr
            if expect_fail and (result.returncode != 1 or not hit):
                failures.append(f"{rule}: bad fixture passed: {result.stderr!r}")
            if not expect_fail and result.returncode != 0:
                failures.append(f"{rule}: fixed fixture failed: {result.stderr!r}")

# A fixed .nix name passes too.
with tempfile.TemporaryDirectory() as root:
    Path(root, "modules/nixos").mkdir(parents=True)
    Path(root, "modules/nixos/foo-bar.nix").write_text("{ }\n")
    if lint(root).returncode != 0:
        failures.append("nix-file-name: a lowercase hyphenated name failed")

# A closure-reading check outside hostClosureChecks fails; moving it inside passes.
REGISTRY = """let
  hostClosureChecks = {
{inside}
  };
in
{
{outside}
}
"""
ENTRY = "    agents = import ./agents.nix { inherit pkgs self; };"
for inside, outside, expect_fail in (("", ENTRY, True), (ENTRY, "", False)):
    with tempfile.TemporaryDirectory() as root:
        Path(root, "tests").mkdir()
        Path(root, "tests/agents.nix").write_text('"${user.home-files}/.claude/agents/x.md"\n')
        Path(root, "tests/linux-checks.nix").write_text(REGISTRY.replace("{inside}", inside).replace("{outside}", outside))
        result = lint(root)
        hit = "host-closure-check: agents.nix" in result.stderr
        if expect_fail != (result.returncode == 1 and hit):
            failures.append(f"host-closure-check: expected {'fail' if expect_fail else 'pass'}: {result.stderr!r}")

SUBJECTS = {
    "feat(home): add a read-only critic agent": True,
    "chore(locks/npm-sentry-dotagents): updated lock files": True,
    "fix: keep it short": True,
    "Fix: capitalized type": False,
    "feat(home): Add capitalized description": False,
    "add sample": False,
    "feat(home): " + "x" * 61: False,
}
for subject, ok in SUBJECTS.items():
    result = lint("--subjects", stdin=subject + "\n")
    if (result.returncode == 0) != ok:
        failures.append(f"subject {subject!r}: expected {'pass' if ok else 'fail'}, got {result.stderr!r}")

with tempfile.TemporaryDirectory() as root:
    message = Path(root, "COMMIT_EDITMSG")
    for text, ok in (("# comment\nfeat: ok\n\nbody\n", True), ("wip\n", False), ("Merge branch 'x'\n", True)):
        message.write_text(text)
        if (lint("--commit-msg", str(message)).returncode == 0) != ok:
            failures.append(f"commit-msg {text!r}: expected {'pass' if ok else 'fail'}")

# The repository itself is clean.
result = lint(TREE)
if result.returncode != 0:
    failures.append("repository tree:\n" + result.stderr)

if failures:
    print("\n".join(failures), file=sys.stderr)
    sys.exit(1)
print("repo-lint: all rules fail their bad fixtures and the tree is clean")
