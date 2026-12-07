# The Context7 MCP server every harness registers: a store-path wrapper that
# reads the published key file when the server starts, so the key never
# enters the store, a config file, or a harness's process arguments. The key
# only raises Context7's rate limits, so a missing or empty file starts the
# server anonymously, the way the ctx7 CLI skill already runs.
{ config, pkgs }:
let
  keyFile = "${import ../security/cli-auth-directory.nix config.my}/context7_api_key";
in
{
  command = "${pkgs.writeShellScript "context7-mcp" ''
    set -eu
    key_file=${pkgs.lib.escapeShellArg keyFile}
    if [ -r "$key_file" ]; then
      CONTEXT7_API_KEY=$(<"$key_file")
      if [ -n "$CONTEXT7_API_KEY" ]; then
        export CONTEXT7_API_KEY
      else
        unset CONTEXT7_API_KEY
      fi
    fi
    exec ${pkgs.context7-mcp}/bin/context7-mcp
  ''}";
}
