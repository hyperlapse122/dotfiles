{ pkgs, ... }:
{
  # macOS installs Renode from the renode/tap Homebrew tap instead; see
  # modules/darwin/homebrew.nix.
  home.packages = [ pkgs.renode ];
}
