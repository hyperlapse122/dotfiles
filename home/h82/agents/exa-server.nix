# The Exa MCP server every harness registers: a store-path wrapper that reads
# the published key file when the server starts, so the key never enters the
# store, a config file, or a harness's process arguments. Without the key
# the wrapper stops with a message instead of letting the server run unable to
# search.
{ config, pkgs }:
let
  keyFile = "${import ../security/cli-auth-directory.nix config.my}/exa_api_key";
  server = import ../../../packages/exa-mcp-server.nix { inherit pkgs; };
in
{
  command = "${pkgs.writeShellScript "exa-mcp" ''
    set -eu
    key_file=${pkgs.lib.escapeShellArg keyFile}
    if [ ! -r "$key_file" ]; then
      echo "exa-mcp: cannot read $key_file. Enable the Exa API key (my.cliAuth.enableExaApiKey on NixOS) and switch, or run host-secrets on macOS." >&2
      exit 1
    fi
    EXA_API_KEY=$(<"$key_file")
    if [ -z "$EXA_API_KEY" ]; then
      echo "exa-mcp: $key_file is empty." >&2
      exit 1
    fi
    export EXA_API_KEY
    exec ${server}/bin/exa-mcp-server
  ''}";
}
