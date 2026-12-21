#!/usr/bin/env bash
set -euo pipefail
python3 - "$1" <<'PYTEST'
import pathlib
import sys

import yaml

jobs = yaml.safe_load(pathlib.Path(sys.argv[1]).read_text())["jobs"]
assert set(jobs) == {"fmt", "agent-check"}
commands = {
    name: "\n".join(step.get("run", "") for step in job["steps"])
    for name, job in jobs.items()
}
assert "nix fmt -- --ci" in commands["fmt"]
assert './scripts/agent-check --range "$BASE" "$HEAD_SHA"' in commands["agent-check"]
assert '--registry-policy "$policy"' in commands["agent-check"]
for command in commands.values():
    assert "nix build" not in command
    assert "nix flake check" not in command
PYTEST
