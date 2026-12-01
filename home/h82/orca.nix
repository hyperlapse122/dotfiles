# Orca from its pinned GitHub release on both platforms: the Linux package
# exposes the orca-ide CLI and a desktop entry, and the macOS package exposes
# Orca.app, which Home Manager copies into ~/Applications/Home Manager Apps,
# plus the orca CLI.
{ pkgs, ... }:
{
  home.packages = [ (import ../../packages/orca.nix { inherit pkgs; }) ];
}
