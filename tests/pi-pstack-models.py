"""Check the pstack model sheet Pi loads.

  pi-pstack-models.py SHEET CATALOG

SHEET is the rendered pstack-models.md and CATALOG the committed Synthetic
snapshot. Every role the pstack skills read must be present, every alias must
map to a synthetic model the snapshot still serves, and every effort level a
role names or runs at must be one that model advertises. The sheet is loaded
by the pstack Pi extension, so a stale model ID would otherwise surface as a
failed dispatch rather than a failed build.
"""
import json
import re
import sys
from pathlib import Path

sheet = Path(sys.argv[1]).read_text()
catalog = json.loads(Path(sys.argv[2]).read_text())["data"]
# The role lines the pstack skills read. Anything else is noise the sheet does
# not need, so the set of role lines is exact.

LEVELS = {"low", "medium", "high", "xhigh", "max"}
EXPECTED = {
    "feature, refactoring",
    "bug-fix",
    "perf-issue",
    "hillclimb",
    "judgment and prose",
    "strongest judgment",
    "arena runners",
    "arena cross-judge pool",
    "swarm workers",
    "interrogate reviewers",
    "thermos reviewers",
    "no-comments reviewer",
}

# The snapshot keeps aliases beside real models, so a model ID whose row is
# an alias must not be reachable from the roles.
real_rows = {
    row["id"]: row for row in catalog
    if not row["id"].startswith(("syn:", "infinite:"))
}

def aliases_line():
    match = re.search(r"^pi models: (.+)$", sheet, re.MULTILINE)
    assert match, "missing pi models: line"
    mapping = {}
    for pair in match.group(1).split(","):
        alias, _, full_id = pair.strip().partition("=")
        assert alias and full_id, "malformed pi models entry: " + pair.strip()
        assert alias not in mapping, "duplicate alias in pi models: " + alias
        mapping[alias] = full_id
    return mapping

pi_models = aliases_line()

for alias, full_id in pi_models.items():
    assert full_id.startswith("synthetic/"), "not a synthetic model: " + full_id
    model_id = full_id.partition("/")[2]
    assert model_id in real_rows, "the snapshot no longer serves " + model_id
    assert real_rows[model_id].get("efforts"), "the snapshot lists no efforts for " + model_id

default_effort_match = re.search(r"^default effort: (.+)$", sheet, re.MULTILINE)
assert default_effort_match, "missing default effort: line"
default_effort = default_effort_match.group(1).strip()
assert default_effort in LEVELS | {"session"}, "unknown default effort: " + default_effort

roles = {}
for line in sheet.splitlines():
    match = re.fullmatch(r"([a-z][a-z0-9 ,-]*): (.+)", line)
    if match is None:
        continue
    name, value = match.groups()
    if name in ("session hook", "default effort", "pi models", "pi agent host"):
        continue
    assert name not in roles, "duplicate role line: " + name
    roles[name] = [entry.strip() for entry in value.split(",")]

assert set(roles) == EXPECTED, "role lines differ: " + repr(sorted(set(roles) ^ EXPECTED))

def level_of(entry):
    alias, _, suffix = entry.partition(" @")
    return alias, suffix.strip() or default_effort

for name, entries in roles.items():
    assert entries and all(entries), "empty model in role " + name
    for entry in entries:
        alias, level = level_of(entry)
        assert alias in pi_models, "unknown alias in role " + name + ": " + alias
        assert alias not in {"inherit-parent", "auto"}, "role must name a model: " + name
        assert level in LEVELS, "unknown effort level: " + level
        row = real_rows[pi_models[alias].partition("/")[2]]
        assert level in row.get("efforts", []), f"{alias} ({row['id']}) does not advertise effort {level}"

for name in ("swarm workers", "thermos reviewers", "no-comments reviewer"):
    assert len(roles[name]) == 1, name + " takes one model"
for name in ("arena runners", "interrogate reviewers", "arena cross-judge pool"):
    assert len(roles[name]) >= 3, name + " needs at least three choices"

hook_lines = [line.strip() for line in sheet.splitlines() if line.strip().startswith("session hook:")]
assert "session hook: on" in hook_lines, "the pstack routing hook must stay on"
assert "session hook: off" not in hook_lines, "the pstack routing hook must stay on"

# The extension matches the line exactly, untrimmed, so the check does too.
host_lines = [line for line in sheet.splitlines() if line.lstrip().startswith("pi agent host:")]
assert host_lines == ["pi agent host: t3"], "subagents inside T3 Code must go through T3 Code delegation: " + repr(host_lines)

print("pi pstack model sheet ok")
