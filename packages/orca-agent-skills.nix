# The skills bundled with the pinned Orca, laid out for the three harnesses:
# `skills/` for OpenCode and omp, `.claude-plugin/plugin.json` so Claude Code
# loads the tree as a plugin, and `omp.yml`, a config overlay naming the
# skills directory. `skillsDir` is the stable path the tree is linked at, so
# the overlay keeps the same text when the pin moves.
{
  pkgs,
  skillsDir,
  orca ? import ./orca.nix { inherit pkgs; },
}:
let
  resources =
    if pkgs.stdenv.hostPlatform.isDarwin then
      "${orca}/Applications/Orca.app/Contents/Resources"
    else
      "${orca}/opt/Orca/resources";

  plugin = builtins.toJSON {
    name = "orca-bundled-skills";
    description = "Skills bundled with Orca ${orca.version}, loaded only in agents Orca launches.";
    inherit (orca) version;
  };
in
pkgs.runCommand "orca-agent-skills-${orca.version}"
  {
    nativeBuildInputs = [ pkgs.nodejs ];
    passthru = { inherit orca; };
  }
  ''
    node ${./orca-agent-skills-extract.js} ${resources} $out
    cp -r --no-preserve=mode ${resources}/skills/agent-browser $out/skills/agent-browser
    mkdir -p $out/.claude-plugin
    printf '%s\n' ${pkgs.lib.escapeShellArg plugin} > $out/.claude-plugin/plugin.json
    printf 'skills:\n  customDirectories:\n    - %s\n' ${pkgs.lib.escapeShellArg "${skillsDir}/skills"} > $out/omp.yml
  ''
