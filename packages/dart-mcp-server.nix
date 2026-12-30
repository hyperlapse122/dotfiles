# The Dart and Flutter MCP server from pub.dev. `dart mcp-server` downloads
# this package on first use and is not pinned, so harnesses run this build.
{ pkgs }:
let
  inherit (pkgs) lib;
  version = "1.2.2";
in
pkgs.buildDartApplication {
  pname = "dart-mcp-server";
  inherit version;

  src = pkgs.fetchzip {
    url = "https://pub.dev/api/archives/dart_mcp_server-${version}.tar.gz";
    stripRoot = false;
    hash = "sha256-5FWUIibZNQTtuJvGMFLGkly9QQoDvlyp5a3u0q9s99g=";
  };

  pubspecLock = lib.importJSON ./dart-mcp-server/pubspec.lock.json;
  dartEntryPoints."bin/dart-mcp-server" = "bin/dart_mcp_server.dart";

  meta = {
    description = "Dart and Flutter MCP server";
    homepage = "https://pub.dev/packages/dart_mcp_server";
    license = lib.licenses.bsd3;
    mainProgram = "dart-mcp-server";
  };
}
