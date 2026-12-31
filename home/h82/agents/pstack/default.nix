# pstack from cursor/plugins. Claude Code installs upstream's own harness tree;
# upstream has none for Codex or Pi, so port.nix derives theirs from it.
{ pkgs, inputs }:
let
  source = inputs.cursor-plugins;
  tree = "${source}/harness/pstack/claude-code";
  inherit (builtins.fromJSON (builtins.readFile "${tree}/plugin.json")) version;
  plugin = "pstack";
  marketplace = "cursor-plugins";
  port = import ./port.nix {
    inherit
      pkgs
      tree
      version
      plugin
      marketplace
      ;
    piModels = pi.models;
    # Pi has no subagent tool of its own. This is the extension its repository
    # ships as an example, at the revision of the pi the user runs.
    piSubagentExtension = "${inputs.pi}/packages/coding-agent/examples/extensions/subagent";
  };
  pi = import ./pi.nix;
in
{
  inherit
    source
    version
    plugin
    marketplace
    ;
  id = "${plugin}@${marketplace}";

  # The port this replaced. Activation unregisters it, because two enabled
  # pstack plugins would both load. Delete once every host has switched past it.
  retired = {
    plugin = "pstack";
    marketplace = "pstack-claude";
    id = "pstack@pstack-claude";
    piPrefix = "git:github.com/michael-denyer/pstack-claude";
  };

  claude = {
    # Claude Code loads every file in ~/.claude/rules into each session.
    sheetPath = ".claude/rules/pstack-models.md";
    sheet = import ./claude.nix;
  };
  codex = {
    sheet = import ./codex.nix;
    marketplaceRoot = port.codex;
  };
  pi = pi // {
    path = ".local/share/agent-plugins/pi-pstack";
    package = port.pi;
    agentNames = port.piAgentNames;
  };
}
