{ pkgs }:

let
  npmRelease = import ./npm-release-package.nix {
    inherit pkgs;
    pname = "firecrawl-mcp";
    release = ./firecrawl-mcp-release.json;
    lockDirectory = ./firecrawl-mcp;
  };
in
pkgs.buildNpmPackage (
  npmRelease.attrs
  // {
    # firecrawl-mcp needs Node 22 or newer.
    nodejs = pkgs.nodejs_24;
    meta = {
      description = "Firecrawl MCP server";
      homepage = "https://github.com/firecrawl/firecrawl-mcp-server";
      license = pkgs.lib.licenses.mit;
      mainProgram = "firecrawl-mcp";
    };
  }
)
