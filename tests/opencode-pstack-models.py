"""Check the pstack model sheet OpenCode loads.

  opencode-pstack-models.py SHEET CATALOG [DEFAULT]

SHEET is the rendered pstack-models.md and CATALOG the committed OpenCode Go
snapshot. DEFAULT, when given, is the root model OpenCode starts a session
with. Every role the pstack skills read must be present, every model must be a
chat model the snapshot still serves, and every effort variant must be one the
snapshot advertises. The sheet is loaded through OpenCode's instructions array,
so a stale model ID would otherwise surface as a failed dispatch rather than a
failed build.
"""
import json
import re
import sys
from pathlib import Path

sheet = Path(sys.argv[1]).read_text()
catalog = json.loads(Path(sys.argv[2]).read_text())["data"]
default = sys.argv[3] if len(sys.argv) > 3 else None
# Embedding rows share the snapshot but cannot serve a subagent.
known = {row["id"]: row for row in catalog if "embedding" not in row["id"]}

roles = {}
for line in sheet.splitlines():
    match = re.fullmatch(r"([a-z][a-z0-9 ,-]*): (.+)", line)
    if match is None:
        continue
    name, value = match.groups()
    if name in ("session hook", "default effort"):
        continue
    assert name not in roles, "duplicate role line: " + name
    roles[name] = [entry.strip() for entry in value.split(",")]

expected = {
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
assert set(roles) == expected, "role lines differ: " + repr(sorted(set(roles) ^ expected))

for name, entries in roles.items():
    assert entries and all(entries), "empty model in role " + name
    for entry in entries:
        assert "@" not in entry, "use #variant, not @level: " + name
        assert entry.startswith("opencode-go/"), "not an OpenCode Go model: " + entry
        model_id, _, variant = entry.split("/", 1)[1].partition("#")
        assert model_id in known, "the snapshot no longer serves " + entry
        if variant:
            levels = known[model_id].get("effort") or []
            assert variant in levels, f"{model_id} does not advertise effort {variant}"

for name in ("swarm workers", "thermos reviewers", "no-comments reviewer"):
    assert len(roles[name]) == 1, name + " takes one model"
for name in ("arena runners", "interrogate reviewers", "arena cross-judge pool"):
    assert len(roles[name]) >= 3, name + " needs at least three choices"

if default is not None:
    assert "#" not in default, "the root model does not retain a #variant"
    assert default.startswith("opencode-go/"), "the root model is not an OpenCode Go model: " + default
    default_id = default.split("/", 1)[1]
    assert default_id in known, "the snapshot no longer serves the root model " + default

assert "session hook: on" in sheet, "the pstack routing hook must stay on"
assert "session hook: off" not in sheet, "the pstack routing hook must stay on"
assert "default effort:" not in sheet, "OpenCode has no effort field"

print("pstack model sheet ok")
