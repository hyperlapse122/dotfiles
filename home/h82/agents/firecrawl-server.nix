# Firecrawl Local's CLI and its MCP server over stdio. The command is the
# installed CLI's store path, so GUI and CLI sessions start it without the
# login shell's PATH. FIRECRAWL_CLOUD=off keeps every MCP call on this
# machine: no search, cloud tools, or cloud retry of a failed scrape.
{ config, pkgs }:
rec {
  package = import ../../../packages/firecrawl-local.nix {
    inherit pkgs;
    chromeExecutable = import ../dev/chrome-executable.nix { inherit config pkgs; };
  };
  command = pkgs.lib.getExe package;
  args = [ "mcp" ];
  env.FIRECRAWL_CLOUD = "off";
}
