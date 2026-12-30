{ pkgs, inputs }:
let
  system = pkgs.stdenv.hostPlatform.system;
  agentTools = import ./agent-tools.nix { inherit pkgs; };
in
{
  agent-browser = import ./agent-browser.nix { inherit pkgs; };
  codex = import ./codex.nix { inherit pkgs; };
  decide = import ./decide.nix { inherit pkgs; };
  impeccable = import ./impeccable.nix { inherit pkgs inputs; };
  orca = import ./orca.nix { inherit pkgs; };
  simlock = import ./simlock.nix { inherit pkgs; };
}
// pkgs.lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
  disko = inputs.disko.packages.${system}.disko;
  # Exposed so the release-tracking workflow invokes the packaged helper
  # rather than running scripts/ with whatever interpreter the runner has.
  agent-plugin-release = agentTools.agentPluginRelease;
  claude-desktop-release = agentTools.claudeDesktopRelease;
  claude-desktop = import ./claude-desktop.nix { inherit pkgs; };
  claude-code-release = agentTools.claudeCodeRelease;
  claude-code = import ./claude-code.nix { inherit pkgs; };
  ant-release = pkgs.writeScriptBin "ant-release" (
    "#!${pkgs.python3}/bin/python3\n" + builtins.readFile ../scripts/ant-release
  );
  ant = import ./ant.nix { inherit pkgs; };
  mise-release = agentTools.miseRelease;
  rust-release = agentTools.rustRelease;
  prezto-release = agentTools.preztoRelease;
  mise = import ./mise.nix { inherit pkgs; };
  overlay-release = pkgs.writeScriptBin "overlay-release" (
    "#!${pkgs.python3}/bin/python3\n" + builtins.readFile ../scripts/overlay-release
  );
  codex-release = agentTools.codexRelease;
  node-repl-release = agentTools.nodeReplRelease;
  orca-release = agentTools.orcaRelease;
  npm-release = agentTools.npmRelease;
  crate-release = agentTools.crateRelease;
  pub-release = agentTools.pubRelease;
  acpx = import ./acpx.nix { inherit pkgs; };
  tanstack-intent = import ./tanstack-intent.nix { inherit pkgs; };
  t3code-release = agentTools.t3codeRelease;
  t3code-speech-catalog = import ./t3code-speech-catalog.nix { inherit pkgs; };
  t3code = import ./t3code.nix { inherit pkgs; };
  synthetic-models-watch = agentTools.syntheticModelsWatch;
  android-sdk-release = agentTools.androidSdkRelease;
}
