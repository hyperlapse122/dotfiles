"""Repository rules that a machine can check, so they need no prose.

usage:
  repo-lint.py [ROOT]          scan the tree at ROOT (default: the current directory)
  repo-lint.py --subjects      check commit subjects, one per line on standard input
  repo-lint.py --commit-msg F  check the subject line of the commit message file F

Exits 1 and prints `path:line: rule: message` for every violation.
"""

import os
import re
import sys

# `.agents` holds dotagents-managed plugin trees the repository git-ignores;
# their internal links name files that are not in this checkout.
SKIP_DIRS = {".git", "node_modules", "result", ".direnv", ".agents"}

# Conventional Commit subject in the history's style: a lowercase type, an
# optional lowercase scope, and a description that does not start uppercase.
SUBJECT = re.compile(
    r"(feat|fix|chore|docs|refactor|test|tests|ci|perf|build|style|revert)"
    r"(\([a-z0-9./_-]+\))?!?: [^A-Z\s].*"
)
SUBJECT_MAX = 72

# Under stdenv's `set -o pipefail`, grep -q exits at the first match and the
# writer can die of SIGPIPE, so the pipeline reports a miss for a match.
PRINTF_GREP_Q = re.compile(r"\bprintf\b[^|\n]*\|\s*grep\s+(-\w*q|--quiet)")
# `ls <glob>` succeeds on no match under stdenv's nullglob (it lists the cwd).
LS_GLOB = re.compile(r"(^|\bif|!|&&|\|\|)\s*ls\s+[^\n|;]*[*?]")
# A statement that starts with `!` is exempt from `set -e`, so it never fails
# the builder unless it is the last command: write `if cmd; then fail; fi`.
BARE_BANG = re.compile(r"\s*!\s+[\w$\[\"']")
NIX_NAME = re.compile(r"[a-z0-9][a-z0-9.-]*\.nix")
MD_LINK = re.compile(r"\]\(([^)\s]+)\)")


def walk(root):
    for directory, dirs, files in os.walk(root):
        dirs[:] = sorted(d for d in dirs if d not in SKIP_DIRS)
        for name in sorted(files):
            path = os.path.join(directory, name)
            yield os.path.relpath(path, root).replace(os.sep, "/"), path


def lines(path):
    with open(path, encoding="utf-8", errors="replace") as handle:
        return handle.read().split("\n")


def scan(root):
    errors = []
    for rel, path in walk(root):
        top = rel.split("/", 1)[0]
        if rel.endswith(".nix") and top in {"modules", "home", "lib", "tests", "packages"}:
            if not NIX_NAME.fullmatch(os.path.basename(rel)):
                errors.append(f"{rel}:1: nix-file-name: use a lowercase hyphenated name")
        if top == "home" and rel.endswith(".nix"):
            for number, line in enumerate(lines(path), 1):
                if re.search(r"\bosConfig\b", line):
                    errors.append(f"{rel}:{number}: no-osconfig: read config.my.* instead of osConfig")
        if top == "tests" and (rel.endswith(".nix") or rel.endswith(".sh")) and not rel.startswith("tests/fixtures/"):
            for number, line in enumerate(lines(path), 1):
                if PRINTF_GREP_Q.search(line):
                    errors.append(f"{rel}:{number}: printf-grep-q: use grep -q <<<\"$value\" instead of a pipe")
                if LS_GLOB.search(line):
                    errors.append(f"{rel}:{number}: ls-glob: test files with [ -e ] or compgen -G, not ls <glob>")
                if BARE_BANG.match(line):
                    errors.append(f"{rel}:{number}: bare-bang: `! cmd` never fails under set -e; use if ... then exit 1")
        # Skills under home/ get their reference files at build time.
        if rel.endswith(".md") and top != "home":
            errors.extend(markdown_links(rel, path))
    errors.extend(host_closure_checks(root))
    return errors


def host_closure_checks(root):
    """A Linux check that reads a host or Home Manager closure must run in the hosts shard."""
    registry = os.path.join(root, "tests/linux-checks.nix")
    if not os.path.isfile(registry):
        return []
    text = "\n".join(lines(registry))
    block = re.search(r"hostClosureChecks = \{(.*?)\n  \};", text, re.S)
    inside = set(re.findall(r"import \./([\w-]+\.nix)", block.group(1) if block else ""))
    found = []
    for name in sorted(set(re.findall(r"import \./([\w-]+\.nix)", text)) - inside):
        path = os.path.join(root, "tests", name)
        if os.path.isfile(path) and re.search(r"home-files|\.toplevel\b", "\n".join(lines(path))):
            number = text.count("\n", 0, text.index(f"./{name}")) + 1
            found.append(f"tests/linux-checks.nix:{number}: host-closure-check: {name} reads a host or Home Manager "
                         "closure; register it in hostClosureChecks")
    return found


def markdown_links(rel, path):
    text = "\n".join(lines(path))
    # Blank out code so examples are not read as links, keeping line numbers.
    text = re.sub(r"```.*?```", lambda m: re.sub(r"[^\n]", " ", m.group(0)), text, flags=re.S)
    text = re.sub(r"`[^`\n]*`", lambda m: " " * len(m.group(0)), text)
    found = []
    for match in MD_LINK.finditer(text):
        target = match.group(1)
        if re.match(r"[A-Za-z][A-Za-z0-9+.-]*:", target) or target.startswith(("#", "/")):
            continue
        resolved = os.path.normpath(os.path.join(os.path.dirname(path), target.split("#", 1)[0]))
        if not os.path.exists(resolved):
            number = text.count("\n", 0, match.start()) + 1
            found.append(f"{rel}:{number}: md-link: {target} does not exist")
    return found


def subjects(stream, label):
    errors = []
    for number, subject in enumerate((s.rstrip("\n") for s in stream), 1):
        if not subject:
            continue
        if not SUBJECT.fullmatch(subject):
            errors.append(f"{label}:{number}: commit-subject: {subject!r} is not a lowercase Conventional Commit subject")
        elif len(subject) > SUBJECT_MAX:
            errors.append(f"{label}:{number}: commit-subject: {len(subject)} characters, the limit is {SUBJECT_MAX}")
    return errors


def main(argv):
    if argv[:1] == ["--subjects"]:
        errors = subjects(sys.stdin, "subjects")
    elif argv[:1] == ["--commit-msg"] and len(argv) == 2:
        first = next((l for l in lines(argv[1]) if l.strip() and not l.startswith("#")), "")
        # Git writes these subjects itself; they are not authored.
        if re.match(r"(Merge|Revert|fixup!|squash!|amend!) ", first):
            return 0
        errors = subjects([first], argv[1])
    elif len(argv) <= 1 and not (argv and argv[0].startswith("-")):
        errors = scan(argv[0] if argv else ".")
    else:
        print(__doc__, file=sys.stderr)
        return 2
    for error in errors:
        print(error, file=sys.stderr)
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
