# The simlock MCP server every harness registers: it leases a simulator or an
# emulator to the session and releases it when the session ends. It talks to
# the login service of home/h82/dev/simlock-service.nix.
{ pkgs }:
{
  command = pkgs.lib.getExe (import ../../../packages/simlock.nix { inherit pkgs; });
  args = [ "mcp" ];
}
