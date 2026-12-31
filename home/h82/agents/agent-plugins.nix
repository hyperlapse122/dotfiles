{
  config,
  pkgs,
  lib,
  inputs,
  ...
}:
let
  agentTools = import ../../../packages/agent-tools.nix { inherit pkgs; };
  syncTool = "${agentTools.agentPluginSync}/bin/agent-plugin-sync";

  # Single source of truth with home/h82/default.nix's package list, so each
  # command's --cli flag can never drift onto a different agent build.
  claudeCode = import ../../../packages/claude-code.nix { inherit pkgs; };

  pstack = import ./pstack { inherit pkgs inputs; };
  base = "${config.home.homeDirectory}/.local/share/agent-plugins/${pstack.plugin}";

  # Read the declared values rather than restating them: claude.nix owns this
  # tier, and the activation unit carries neither home.packages on PATH nor
  # home.sessionVariables, so the CLI would otherwise run on upstream defaults.
  claudeEnvKeys = [
    "DISABLE_AUTOUPDATER"
    "CLAUDE_CODE_DISABLE_AUTO_MEMORY"
  ];
  claudeEnv = lib.concatMapStringsSep " " (
    key: "${key}=${lib.escapeShellArg (toString config.home.sessionVariables.${key})}"
  ) (lib.filter (key: config.home.sessionVariables ? ${key}) claudeEnvKeys);

  syncInvocation = ''
    env ${claudeEnv} ${syncTool} \
      --harness claude \
      --cli ${claudeCode}/bin/claude \
      --source ${pstack.source} \
      --base ${lib.escapeShellArg base} \
      --segment ${lib.escapeShellArg pstack.version} \
      --plugin ${lib.escapeShellArg pstack.plugin} \
      --marketplace ${lib.escapeShellArg pstack.marketplace} \
      --retire-marketplace ${lib.escapeShellArg pstack.retired.marketplace}'';

in
{
  # Run after installPackages so a sync failure cannot prevent package
  # installation. linkGeneration runs later.
  #
  # The version-keyed path is created here rather than declared as a Home
  # Manager file: this entry runs before linkGeneration, so a declared link
  # would not yet exist when the wiring reads it, and creating it here also
  # keeps the superseded version present until the new one is wired.
  home.activation.agentPlugins = lib.hm.dag.entryAfter [ "installPackages" ] ''
    if [[ -v DRY_RUN ]]; then
      ${syncInvocation} --dry-run
    else
      ${syncInvocation}
    fi
  '';

  # Every harness hides pstack's skills from the model, so writing-lenses, which
  # names unslop for English, carries its own copy.
  my.agentSkillReferences.writing-lenses.unslop = "${pstack.source}/pstack/skills/unslop";
}
