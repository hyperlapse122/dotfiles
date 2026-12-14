# Figma's remote MCP server over streamable HTTP. Figma's registration
# endpoint refuses the client name `pi`, so this client was registered once
# as `Codex` with the loopback redirect URI for callbackPort. The client id
# is not a secret and stays in this declaration; the secret is the published
# `figma_mcp_client_secret` file, which pi reads at run time.
{ config }:
let
  keyDirectory = import ../security/cli-auth-directory.nix config.my;
in
{
  url = "https://mcp.figma.com/mcp";
  clientId = "tt83eqo3B7IaFvOM6rP5t3";
  clientSecretFile = "${keyDirectory}/figma_mcp_client_secret";
  callbackPort = 8765;
}
