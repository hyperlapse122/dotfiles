"""Compare a Claude Code agent's parsed frontmatter with its declared values.

Usage: claude-agents.py <frontmatter.json> <label> <expected.json>

Prints one line per mismatch and exits non-zero when any field differs.
"""

import json
import sys


def tool_names(value):
    # Claude Code accepts the allowlist as a YAML list or a comma-separated string.
    if isinstance(value, str):
        return [name.strip() for name in value.split(",") if name.strip()]
    if isinstance(value, list) and all(isinstance(name, str) for name in value):
        return [name.strip() for name in value]
    return None


def main():
    frontmatter_path, label, expected_path = sys.argv[1:4]
    with open(frontmatter_path) as handle:
        frontmatter = json.load(handle)
    with open(expected_path) as handle:
        expected = json.load(handle)

    errors = []
    if not isinstance(frontmatter, dict):
        errors.append(f"frontmatter is not a mapping: {frontmatter!r}")
        frontmatter = {}

    for field in ("name", "model", "effort"):
        if frontmatter.get(field) != expected[field]:
            errors.append(f"{field} is {frontmatter.get(field)!r}, expected {expected[field]!r}")

    turns = frontmatter.get("maxTurns")
    if isinstance(turns, bool) or turns != expected["maxTurns"]:
        errors.append(f"maxTurns is {turns!r}, expected {expected['maxTurns']!r}")

    # A missing tools key grants every tool, so absence is a failure, not a default.
    tools = tool_names(frontmatter.get("tools"))
    if tools is None or len(tools) != len(set(tools)) or set(tools) != set(expected["tools"]):
        errors.append(f"tools is {frontmatter.get('tools')!r}, expected exactly {expected['tools']!r}")

    if "skills" in frontmatter:
        errors.append(f"skills is {frontmatter['skills']!r}, expected no preloaded skill")

    description = frontmatter.get("description")
    if not isinstance(description, str) or not description.strip():
        errors.append(f"description is {description!r}, expected a non-empty string")

    for error in errors:
        print(f"advice agent on {label}: {error}", file=sys.stderr)
    sys.exit(1 if errors else 0)


if __name__ == "__main__":
    main()
