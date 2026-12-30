# The Dart and Flutter MCP server from pub.dev. `dart mcp-server` downloads
# this package on first use and is not pinned, so harnesses run this build.
# scripts/pub-release writes the release and lock files.
{ pkgs }:
let
  inherit (pkgs) lib;
  release = lib.importJSON ./dart-mcp-server-release.json;
  archive = pkgs.fetchurl {
    url = "https://pub.dev/api/archives/dart_mcp_server-${release.version}.tar.gz";
    inherit (release) hash;
  };
in
pkgs.buildDartApplication {
  pname = "dart-mcp-server";
  inherit (release) version;

  # A pub.dev archive has no top-level directory.
  src = pkgs.runCommand "source" { } ''
    mkdir "$out"
    tar -xzf ${archive} -C "$out"
  '';

  pubspecLock = lib.importJSON ./dart-mcp-server/pubspec.lock.json;
  dartEntryPoints."bin/dart-mcp-server" = "bin/dart_mcp_server.dart";

  meta = {
    description = "Dart and Flutter MCP server";
    homepage = "https://pub.dev/packages/dart_mcp_server";
    license = lib.licenses.bsd3;
    mainProgram = "dart-mcp-server";
  };
}
