# Spotlight's own plist and killall come from macOS at activation, where
# /usr/libexec and /usr/bin are on PATH.
{ pkgs }:
pkgs.writeShellApplication {
  name = "macos-spotlight-exclusions";
  runtimeInputs = [ pkgs.python3 ];
  text = ''exec python3 ${../scripts/macos-spotlight-exclusions.py} "$@"'';
}
