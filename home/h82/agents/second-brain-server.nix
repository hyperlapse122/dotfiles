# Second Brain's remote MCP server over streamable HTTP. It signs in with OAuth:
# each harness finds the authorization server through the URL's protected
# resource metadata and keeps the tokens in its own store, so no credential
# enters the repository or a configuration file. Its `memory:read` and
# `memory:write` scopes cover the store the shared instructions tell agents to
# use for everything they would otherwise keep in a harness's own memory.
{
  url = "https://brain.h82.dev/mcp";
}
