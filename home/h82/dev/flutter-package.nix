# The Flutter SDK this user runs, shared by the profile and the Dart MCP server.
{ config, pkgs }:
import ../../../packages/flutter.nix {
  inherit pkgs;
  androidSdk = import ../../../packages/android-sdk.nix { inherit pkgs; };
  javaHome = config.programs.java.package.home;
  chromeExecutable = import ./chrome-executable.nix { inherit config pkgs; };
}
