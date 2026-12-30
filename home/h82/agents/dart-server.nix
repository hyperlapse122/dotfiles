# The Dart and Flutter MCP server every harness registers. The SDK flags name
# the installed SDK by store path, so a session without the login PATH finds
# it, and apps the server launches get the wrapped Flutter's Android SDK, JDK,
# and Chrome defaults. The server leaves launch_app and the other app
# lifecycle tools off unless enabled.
{ config, pkgs }:
let
  flutter = import ../dev/flutter-package.nix { inherit config pkgs; };
in
{
  command = pkgs.lib.getExe (import ../../../packages/dart-mcp-server.nix { inherit pkgs; });
  args = [
    "--dart-sdk"
    "${flutter}/bin/cache/dart-sdk"
    "--flutter-sdk"
    "${flutter}"
    "--enable"
    "flutter_app_lifecycle"
  ];
}
