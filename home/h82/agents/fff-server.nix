# The fff MCP server Claude Code, OpenCode and omp each register: one command
# and argument list, rendered into each harness's own entry shape (claude.nix,
# opencode.nix, omp.nix). The store path rather than a
# PATH lookup, because GUI and CLI sessions do not inherit the login shell's
# PATH. --no-update-check, because only a nixpkgs bump can update it.
{ pkgs }:
{
  command = "${pkgs.fff-mcp}/bin/fff-mcp";
  args = [ "--no-update-check" ];
}
