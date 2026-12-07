"""Check the pstack model sheet omp loads.

  omp-pstack-models.py SHEET ALLOW

SHEET is the rendered pstack-models.md and ALLOW a JSON array of the model
selectors task.perCallModelAllow admits. Every role the pstack skills read must
be present, every model must be synthetic and carry a reasoning level, and the
model under that level must be allowed for a per-call task. The sheet is read by
the pstack skills, so a stale model would otherwise surface as a failed dispatch
rather than a failed build.
"""
import json
import re
import sys
from pathlib import Path

sheet = Path(sys.argv[1]).read_text()
allow = set(json.loads(Path(sys.argv[2]).read_text()))

roles = {}
for line in sheet.splitlines():
    match = re.fullmatch(r"([a-z][a-z0-9 ,-]*): (.+)", line)
    if match is None:
        continue
    name, value = match.groups()
    if name == "session hook":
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
        assert entry.startswith("synthetic/"), "not a synthetic model: " + entry
        match = re.fullmatch(
            r"synthetic/(.+):(minimal|low|medium|high|xhigh|max)", entry
        )
        assert match is not None, "missing or invalid reasoning level: " + entry
        model = "synthetic/" + match.group(1)
        assert model in allow, "not allowed by task.perCallModelAllow: " + model

for name in ("swarm workers", "thermos reviewers", "no-comments reviewer"):
    assert len(roles[name]) == 1, name + " takes one model"
for name in ("arena runners", "interrogate reviewers", "arena cross-judge pool"):
    assert len(roles[name]) >= 3, name + " needs at least three choices"

assert "session hook: on" in sheet, "the pstack routing hook must stay on"
assert "session hook: off" not in sheet, "the pstack routing hook must stay on"
assert "default effort:" not in sheet, "omp carries the effort in the selector"

print("pstack model sheet ok")
