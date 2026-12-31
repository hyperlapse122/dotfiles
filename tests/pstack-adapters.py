"""Check that the Codex and Pi adapters cover upstream's Claude Code adapter.

  pstack-adapters.py UPSTREAM ADAPTER...

UPSTREAM's tables name each Cursor term the skills use in their first column.
A term upstream adds there needs a row here too, or the Codex and Pi agents
meet a name nothing explains.
"""
import re
import sys
from pathlib import Path

# Terms about how Claude Code itself reads a Cursor value.
SKIPPED = {
    # The Models table maps every foreign slug through the role's sheet line.
    "claude-<family>-<version>-<effort>[-fast]",
    "claude-opus-5-5-xhigh",
    "gemini-*",
    "opus high",
    # port.nix writes Pi's agent files with a Pi model or none.
    "model:",
    # Covered by the Cursor Automations sentence.
    "update_state",
    "api2.cursor.sh/automations",
    "SendToUser",
}


def terms(text):
    rows = re.findall(r"^\| (.+?) \| .+ \|$", text, re.MULTILINE)
    return {term for row in rows for term in re.findall(r"`([^`]+)`", row)} - SKIPPED


upstream = terms(Path(sys.argv[1]).read_text())
assert len(upstream) > 20, "upstream's adapter tables changed shape"
missing = {
    path: sorted(term for term in upstream if f"`{term}`" not in Path(path).read_text())
    for path in sys.argv[2:]
}
assert not any(missing.values()), "Cursor terms without a mapping: " + repr(missing)
print("pstack adapters ok")
