/*
  Check interface:

    import ./tests/claude-agents.nix { inherit pkgs self; }

  Native Darwin callers pass explicit `entries`, each { name, user }, from
  production, bootstrap, and fixture hosts.

  Asserts that the read-only advice subagent reaches ~/.claude/agents/ on every
  Home Manager user environment, production and bootstrap alike, with the model,
  effort, tool allowlist, and turn bound it is declared with.

  Also asserts that the pstack model sheet reaches
  ~/.claude/rules/pstack-models.md, which Claude Code loads into each session.

  Verifies, per user environment:
  - exactly one enabled Home Manager file targets .claude/agents/advice.md,
    resolved by `target` rather than attribute name, so a retargeted or
    disabled entry fails.
  - no Home Manager file targets the .claude/agents directory itself, which
    would make the directory read-only and hide agents the user adds.
  - the materialized file in `home-files` exists, and its frontmatter, parsed
    as YAML rather than read as raw text, names the agent `advice`, selects
    model `fable` at effort `medium`, allows exactly Read, Grep, and Glob,
    bounds a call at 20 turns, preloads no skill, and carries a description.
    Parsing catches a quoted empty value that a text match would accept, and
    an absent `tools` key fails because it would grant every tool.

  Reading `home-files` pulls in the Home Manager generation closure, so on
  Linux this check is registered in `hostClosureChecks`.
*/
{
  pkgs,
  self ? { },
  entries ? null,
}:
let
  inherit (pkgs) lib;
  configurations = import ./lib/configurations.nix { inherit pkgs self; };
  userEntries = if entries == null then configurations.userEntries else entries;
  esc = value: lib.escapeShellArg (toString value);

  agentTarget = ".claude/agents/advice.md";
  agentsDirectory = ".claude/agents";
  sheetTarget = ".claude/rules/pstack-models.md";

  expected = {
    name = "advice";
    model = "fable";
    effort = "medium";
    tools = [
      "Read"
      "Grep"
      "Glob"
    ];
    maxTurns = 20;
  };

  targets =
    target: user:
    lib.filter (file: (file.target or "") == target) (lib.attrValues (user.home.file or { }));

  assertEntry =
    entry:
    let
      inherit (entry) name user;
      agentFiles = targets agentTarget user;
      agentFile = if lib.length agentFiles == 1 then lib.head agentFiles else null;
      directoryFiles = targets agentsDirectory user;
      sheetFiles = targets sheetTarget user;
      homeFiles = user.home-files or null;
    in
    lib.optionalString (lib.length agentFiles != 1) ''
      echo ${esc "expected 1 home.file for ~/${agentTarget} on ${name}, found ${toString (lib.length agentFiles)}"} >&2
      failed=1
    ''
    + lib.optionalString (agentFile != null && !(agentFile.enable or false)) ''
      echo ${esc "home.file for ~/${agentTarget} on ${name} is not enabled"} >&2
      failed=1
    ''
    + lib.optionalString (lib.length sheetFiles != 1) ''
      echo ${esc "expected 1 home.file for ~/${sheetTarget} on ${name}, found ${toString (lib.length sheetFiles)}"} >&2
      failed=1
    ''
    + lib.optionalString (directoryFiles != [ ]) ''
      echo ${esc "a home.file targets ~/${agentsDirectory} itself on ${name}, which hides user agents"} >&2
      failed=1
    ''
    + (
      if homeFiles == null then
        ''
          echo ${esc "no materialized home-files on ${name}"} >&2
          failed=1
        ''
      else
        ''
          agent=${esc "${homeFiles}/${agentTarget}"}
          if ! grep -qx '# defaults: 3' ${esc "${homeFiles}/${sheetTarget}"}; then
            echo ${esc "~/${sheetTarget} on ${name} is missing or lacks the defaults line poteto-mode looks for"} >&2
            failed=1
          fi
          if [ ! -f "$agent" ]; then
            echo ${esc "~/${agentTarget} is not materialized on ${name}"} >&2
            failed=1
          elif ! yq --front-matter=extract -o=json '.' "$agent" > frontmatter.json; then
            echo ${esc "~/${agentTarget} on ${name} has no parseable YAML frontmatter"} >&2
            failed=1
          elif ! python3 ${./claude-agents.py} frontmatter.json ${esc name} ${expectedJson}; then
            failed=1
          fi
        ''
    );

  expectedJson = pkgs.writeText "claude-advice-agent-expected.json" (builtins.toJSON expected);
in
pkgs.runCommand "claude-agents-tests"
  {
    nativeBuildInputs = [
      pkgs.python3
      pkgs.yq-go
    ];
  }
  ''
    ${lib.optionalString (entries == null) configurations.guard}
    ${lib.optionalString (userEntries == [ ]) ''
      echo 'no user environments to check the Claude Code agents on' >&2
      exit 1
    ''}
    failed=0
    ${lib.concatMapStrings assertEntry userEntries}
    if [ "$failed" -ne 0 ]; then
      exit 1
    fi
    touch "$out"
  ''
