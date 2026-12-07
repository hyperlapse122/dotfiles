# The store-path commands of the MCP servers that a user's key directory or
# package set decides, and the checks of the two key-reading wrappers.
#
#   mcp = import ./lib/mcp-commands.nix { inherit pkgs lib; };
#   mcp.commands entry.user    # { decide, exa, context7 }
#   mcp.wrapperChecks entry    # shell that fails the build when a wrapper is wrong
#
# The wrapper paths come from the server definitions, because a store path
# cannot be written down independently. wrapperChecks therefore reads each
# script to prove what the path is: the key file the host publishes, the
# packaged server it execs, and that it never prints the key.
{ pkgs, lib }:
let
  agents = ../../home/h82/agents;
  exaExecutable = "${import ../../packages/exa-mcp-server.nix { inherit pkgs; }}/bin/exa-mcp-server";
  context7Executable = "${pkgs.context7-mcp}/bin/context7-mcp";
  keyDirectory =
    user: if user.my.kind == "nixos" then "/run/secrets/cli-auth" else user.my.secrets.stateDir;

  commands =
    user:
    let
      decide = lib.findFirst (package: (package.pname or "") == "decide") null (
        user.home.packages or [ ]
      );
    in
    {
      decide = if decide == null then "/missing/bin/decide-mcp" else "${decide}/bin/decide-mcp";
      exa =
        (import (agents + "/exa-server.nix") {
          config = user;
          inherit pkgs;
        }).command;
      context7 =
        (import (agents + "/context7-server.nix") {
          config = user;
          inherit pkgs;
        }).command;
    };
in
{
  inherit commands;

  wrapperChecks =
    entry:
    let
      user = entry.user;
      commands' = commands user;
      directory = keyDirectory user;
      check =
        {
          name,
          command,
          keyFile,
          exec,
          variable,
        }:
        ''
          if ! [ -x ${command} ]; then
            echo '${name}: ${command} is not an executable script on ${entry.name}' >&2
            failed=1
          fi
          if ! grep -qF -- ${lib.escapeShellArg keyFile} ${command}; then
            echo '${name} does not read ${keyFile} on ${entry.name}' >&2
            failed=1
          fi
          if ! grep -qxF -- ${lib.escapeShellArg "exec ${exec}"} ${command}; then
            echo '${name} does not exec ${exec} on ${entry.name}' >&2
            failed=1
          fi
          if grep -nE -- '(echo|printf|xtrace|set -[a-z]*x).*${variable}' ${command}; then
            echo '${name} prints or traces ${variable} on ${entry.name}' >&2
            failed=1
          fi
          if grep -qE -- '${variable}=[A-Za-z0-9]' ${command}; then
            echo '${name} embeds a literal ${variable} on ${entry.name}' >&2
            failed=1
          fi
        '';
    in
    ''
      ${check {
        name = "exa-mcp";
        command = commands'.exa;
        keyFile = "${directory}/exa_api_key";
        exec = exaExecutable;
        variable = "EXA_API_KEY";
      }}
      ${check {
        name = "context7-mcp";
        command = commands'.context7;
        keyFile = "${directory}/context7_api_key";
        exec = context7Executable;
        variable = "CONTEXT7_API_KEY";
      }}
    '';
}
