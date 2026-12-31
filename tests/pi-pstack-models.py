"""Check the models Pi's pstack roles run on.

  pi-pstack-models.py SHEET AGENTS CATALOG

SHEET is the rendered model sheet, AGENTS the generated agent files, and
CATALOG the committed Synthetic snapshot. Pi's subagent tool takes no model, so
a role's alias reaches one only through the agent file `<type>-<alias>.md`. A
missing file, a model the snapshot no longer serves, or an effort it does not
advertise would otherwise surface as a failed dispatch.
"""
import json
import re
import sys
from pathlib import Path

sheet = Path(sys.argv[1]).read_text()
agents = Path(sys.argv[2])
catalog = json.loads(Path(sys.argv[3]).read_text())["data"]

TYPES = ("poteto-agent", "comment-sicko", "general-purpose", "explore")
PANELS = {"arena runners", "arena cross-judge pool", "interrogate reviewers"}
# The role lines the pstack skills read.
ROLES = PANELS | {
    "feature, refactoring",
    "bug-fix",
    "perf-issue",
    "hillclimb",
    "judgment and prose",
    "swarm workers",
}

# The snapshot keeps aliases beside real models; a role must reach a real one.
efforts = {
    row["id"]: row.get("efforts") or [] for row in catalog
    if not row["id"].startswith(("syn:", "infinite:"))
}


def frontmatter(name):
    text = (agents / (name + ".md")).read_text()
    head = text.split("---\n")[1]
    fields = dict(line.split(": ", 1) for line in head.splitlines())
    return {key: json.loads(value) for key, value in fields.items()}


roles = {}
for name, value in re.findall(r"^([a-z][a-z ,-]*): (.+)$", sheet, re.MULTILINE):
    assert name not in roles, "duplicate role line: " + name
    roles[name] = value.split(", ")
assert set(roles) == ROLES, "role lines differ: " + repr(sorted(set(roles) ^ ROLES))

for name, aliases in roles.items():
    if name in PANELS:
        assert len(set(aliases)) >= 3, name + " needs at least three models"
    else:
        assert len(aliases) == 1, name + " takes one model"

for kind in TYPES:
    assert "model" not in frontmatter(kind), kind + " must run on the session model"
    for alias in {alias for aliases in roles.values() for alias in aliases}:
        fields = frontmatter(f"{kind}-{alias}")
        assert fields["name"] == f"{kind}-{alias}", fields
        assert fields["description"], fields
        provider, _, rest = fields["model"].partition("/")
        model, _, effort = rest.rpartition(":")
        assert provider == "synthetic", "not a synthetic model: " + fields["model"]
        assert model in efforts, "the snapshot no longer serves " + model
        assert effort in efforts[model], f"{alias} ({model}) does not advertise effort {effort}"

print("pi pstack models ok")
