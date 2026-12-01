{ pkgs, ... }:
{
  home.packages = [ (import ../../packages/orca.nix { inherit pkgs; }) ];
}
