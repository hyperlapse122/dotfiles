# `skillsDir` is the stable path the tree is linked at, so the omp overlay
# keeps the same text when the pin moves.
#
# Each SKILL.md comes from Orca's repository at the pinned release tag, fetched
# with the digest scripts/orca-release read from the tag's bundled skill
# manifest. The build compares those digests with the manifest the installed
# app ships, so the tree always matches the skills that app installs.
{
  pkgs,
  skillsDir,
  orca ? import ./orca.nix { inherit pkgs; },
}:
let
  inherit (pkgs) lib;
  pin = builtins.fromJSON (builtins.readFile ./orca-release.json);
  skills = pin.skills or (throw "packages/orca-release.json pins no Orca skills; run orca-release");

  resources =
    if pkgs.stdenv.hostPlatform.isDarwin then
      "${orca}/Applications/Orca.app/Contents/Resources"
    else
      "${orca}/opt/Orca/resources";

  skillFile =
    name: skill:
    pkgs.fetchurl {
      name = "orca-skill-${name}-SKILL.md";
      url = "https://raw.githubusercontent.com/stablyai/orca/v${orca.version}/skills/${name}/SKILL.md";
      inherit (skill) hash;
    };

  pinned = pkgs.writeText "orca-pinned-skills.json" (
    builtins.toJSON (lib.mapAttrs (_: skill: skill.sha256) skills)
  );

  plugin = builtins.toJSON {
    name = "orca-bundled-skills";
    description = "Skills bundled with Orca ${orca.version}, loaded only in agents Orca launches.";
    inherit (orca) version;
  };
in
assert lib.assertMsg (
  pin.version == orca.version
) "packages/orca-release.json pins skills for Orca ${pin.version}, not ${orca.version}";
pkgs.runCommand "orca-agent-skills-${orca.version}"
  {
    nativeBuildInputs = [ pkgs.jq ];
    passthru = { inherit orca; };
  }
  ''
    shipped=$(jq -S 'if [.skills[].files | length == 1 and .[0].path == "SKILL.md"] | all
      then [.skills[] | {key: .name, value: .files[0].exactSha256}] | from_entries
      else error("a bundled skill ships files other than one SKILL.md") end' \
      ${resources}/skills/current-manifest.json)
    if [ "$shipped" != "$(jq -S . ${pinned})" ]; then
      echo "orca-agent-skills: the skills pinned in packages/orca-release.json differ from those Orca ${orca.version} ships; run orca-release" >&2
      exit 1
    fi
    ${lib.concatStrings (
      lib.mapAttrsToList (name: skill: ''
        install -Dm444 ${skillFile name skill} $out/skills/${name}/SKILL.md
      '') skills
    )}
    cp -r --no-preserve=mode ${resources}/skills/agent-browser $out/skills/agent-browser
    mkdir -p $out/.claude-plugin
    printf '%s\n' ${lib.escapeShellArg plugin} > $out/.claude-plugin/plugin.json
    printf 'skills:\n  customDirectories:\n    - %s\n' ${lib.escapeShellArg "${skillsDir}/skills"} > $out/omp.yml
  ''
