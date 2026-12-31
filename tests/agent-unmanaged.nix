# Check materialized profiles and Home Manager deliveries on each native platform.
{
  pkgs,
  entries,
  inputs,
}:
let
  pstack = import ../home/h82/agents/pstack { inherit pkgs inputs; };
  manifest = pkgs.writeText "agent-unmanaged.json" (
    builtins.toJSON (
      map (entry: {
        inherit (entry) name;
        files = toString entry.user.home-files;
        profile = toString entry.user.home.path;
        # The links Home Manager places under ~/.pi, all of which pi only reads:
        # one file link per pstack agent and one directory link per shared skill.
        piLinks =
          map (name: ".pi/agent/agents/${name}.md") pstack.pi.agentNames
          ++ map (name: ".pi/agent/skills/${name}") (builtins.attrNames entry.user.my.agentSkills);
      }) entries
    )
  );
in
pkgs.runCommand "agent-unmanaged" { nativeBuildInputs = [ pkgs.python3 ]; } ''
  python3 ${./agent-unmanaged.py} ${manifest}
  touch $out
''
