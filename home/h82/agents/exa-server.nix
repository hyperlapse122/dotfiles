# Exa's remote MCP server over streamable HTTP. keyFile is the published key
# file each harness reads at run time to build `Authorization: Bearer <key>`,
# so the key never enters the store or a configuration file. Exa also answers
# without a key, within its anonymous limits.
{ config }:
{
  url = "https://mcp.exa.ai/mcp";
  keyFile = "${import ../security/cli-auth-directory.nix config.my}/exa_api_key";
}
