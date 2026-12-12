# JPI Brain's remote MCP server over streamable HTTP. It signs in with OAuth:
# each harness finds the authorization server through the URL's protected
# resource metadata and keeps the tokens in its own store, so no credential
# enters the repository or a configuration file.
{
  url = "https://brain.jpi.app/mcp";
}
