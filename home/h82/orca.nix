{
  config,
  lib,
  pkgs,
  ...
}:
let
  orca = import ../../packages/orca.nix { inherit pkgs; };

  # The launch variables name this stable link rather than the store path, so
  # they stay valid when the pin moves.
  skillsDir = "${config.home.homeDirectory}/.local/share/orca-agent-skills";
  skillTree = import ../../packages/orca-agent-skills.nix { inherit pkgs orca skillsDir; };
  opencodeConfig = builtins.toJSON { skills.paths = [ "${skillsDir}/skills" ]; };

  # Orca agent ids. Agent Teams starts Claude Code on its own id, and OpenCode
  # has one id per major version.
  declared = pkgs.writeText "orca-agent-skills.json" (
    builtins.toJSON {
      claude.CLAUDE_CODE_PLUGIN_DIRS = skillsDir;
      claude-agent-teams.CLAUDE_CODE_PLUGIN_DIRS = skillsDir;
      opencode.OPENCODE_CONFIG_CONTENT = opencodeConfig;
      opencode2.OPENCODE_CONFIG_CONTENT = opencodeConfig;
      omp.PI_CONFIG_FILES = "${skillsDir}/omp.yml";
    }
  );
  helper = import ../../packages/orca-agent-skills-helper.nix { inherit pkgs orca declared; };

  inherit (pkgs.stdenv.hostPlatform) isDarwin;

  # Orca counts its CLI as installed only when the first `orca` on PATH is a
  # symlink whose own target is the running app's launcher. The profile's
  # `orca` points into the store, which Orca reads as a conflicting command and
  # answers with its CLI setup prompt, so on macOS the profile carries only the
  # app and the link below goes straight to the copy copyApps makes.
  appsDirectory = config.targets.darwin.copyApps.directory or "Applications/Home Manager Apps";
  orcaApp = pkgs.stdenvNoCC.mkDerivation {
    inherit (orca) pname version meta;
    dontUnpack = true;
    installPhase = ''
      mkdir -p $out/Applications
      ln -s ${orca}/Applications/Orca.app $out/Applications/Orca.app
    '';
  };
in
{
  home.packages = [
    (if isDarwin then orcaApp else orca)
    helper
  ];

  home.file.".local/share/orca-agent-skills".source = skillTree;

  # Orca owns its settings and is often closed or busy during a switch, so a
  # failed apply warns instead of stopping the rebuild. The helper itself
  # exits non-zero, and running `orca-agent-skills` with Orca open applies the
  # same values by hand.
  home.activation = {
    orcaAgentSkills = lib.hm.dag.entryAfter [ "installPackages" ] ''
      if [[ -v DRY_RUN ]]; then
        echo "orca-agent-skills: would apply the agent launch variables to Orca"
      elif ! ${helper}/bin/orca-agent-skills; then
        echo "orca-agent-skills: Orca did not take the agent launch variables; run orca-agent-skills with Orca open" >&2
      fi
    '';
  }
  // lib.optionalAttrs isDarwin {
    orcaCli = lib.hm.dag.entryAfter [ "copyApps" ] ''
      run mkdir -p "$HOME/.local/bin"
      run ln -sfn "$HOME/${appsDirectory}/Orca.app/Contents/Resources/bin/orca" "$HOME/.local/bin/orca"
    '';
  };
}
