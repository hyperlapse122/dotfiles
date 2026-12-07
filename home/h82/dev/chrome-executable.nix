# The Google Chrome this user runs: the Homebrew cask on macOS, and on NixOS
# the same google-chrome package home.packages installs.
{ config, pkgs }:
if config.my.kind == "darwin" then
  "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
else
  pkgs.lib.getExe pkgs.google-chrome
