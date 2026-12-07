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
        # The one file under ~/.pi that Home Manager links: pi reads the pstack
        # sheet and never writes it.
        piLinks = [ (import ../home/h82/agents/pi/pstack-models.nix).path ];
      }) entries
    )
  );
in
pkgs.runCommand "agent-unmanaged" { nativeBuildInputs = [ pkgs.python3 ]; } ''
  python3 ${./agent-unmanaged.py} ${manifest}
  touch $out
''
