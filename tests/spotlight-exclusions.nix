/*
  Check interface:

    import ./tests/spotlight-exclusions.nix { inherit pkgs; }

  Runs tests/test_spotlight_exclusions.py against the packaged
  scripts/macos-spotlight-exclusions.py, with a killall stub recording each
  restart:

  - missing paths are appended to Exclusions, one line each, then mds is
    restarted once;
  - a list that already holds them is left alone, silently, with no restart;
  - entries this configuration does not own, string or dictionary, survive in
    place and in order;
  - a binary plist is written back as a binary plist;
  - the file keeps its mode and owner;
  - a missing or unwritable plist warns once, exits 0, and restarts nothing;
  - a relative path is refused with a usage error and changes nothing.
*/
{ pkgs }:
let
  tool = import ../packages/macos-spotlight-exclusions.nix { inherit pkgs; };
in
pkgs.runCommand "macos-spotlight-exclusions-tests" { nativeBuildInputs = [ pkgs.python3 ]; } ''
  python3 ${./test_spotlight_exclusions.py} ${pkgs.lib.getExe tool}
  touch "$out"
''
