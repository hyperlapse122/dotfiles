# Check materialized profiles and Home Manager deliveries on each native platform.
{
  pkgs,
  entries,
}:
let
  manifest = pkgs.writeText "agent-unmanaged.json" (
    builtins.toJSON (
      map (entry: {
        inherit (entry) name;
        files = toString entry.user.home-files;
        profile = toString entry.user.home.path;
        # The links Home Manager places under ~/.pi, all of which pi only reads:
        # the pstack sheet and one directory link per shared skill.
        piLinks = [
          (import ../home/h82/agents/pi/pstack-models.nix).path
        ]
        ++ map (name: ".pi/agent/skills/${name}") (builtins.attrNames entry.user.my.agentSkills);
      }) entries
    )
  );
in
pkgs.runCommand "agent-unmanaged" { nativeBuildInputs = [ pkgs.python3 ]; } ''
  python3 ${./agent-unmanaged.py} ${manifest}
  touch $out
''
