# Context7's remote MCP server over streamable HTTP. keyFile is the published
# key file each harness reads at run time to build `Authorization: Bearer
# <key>`, so the key never enters the store or a configuration file. The key
# only raises Context7's rate limits; the server also answers without one.
{ config }:
{
  url = "https://mcp.context7.com/mcp";
  keyFile = "${import ../security/cli-auth-directory.nix config.my}/context7_api_key";
}
