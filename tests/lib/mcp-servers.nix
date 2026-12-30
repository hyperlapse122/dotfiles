# The MCP servers whose entries a user's key directory or package set decides,
# and the checks of the two run-time header scripts.
#
#   mcp = import ./lib/mcp-servers.nix { inherit pkgs lib; };
#   mcp.servers entry.user    # { dart, decide, firecrawl, exa, context7 }
#   mcp.helperChecks entry    # shell that fails the build when a script is wrong
#
# exa and context7 carry their URL and key file written here, independently of
# the server definitions, plus the store paths of the scripts that the
# definitions produce. A store path cannot be written down independently, so
# helperChecks runs each script against a scratch key file to prove what the
# path does: it reads the key file the host publishes, prints the header of
# its harness (JSON for Claude Code and Codex, and a bare `Bearer ` for pi,
# which rejects empty output) or no header when the key is missing or empty,
# and prints nothing to standard error.
{ pkgs, lib }:
let
  agents = ../../home/h82/agents;
  bearer = import (agents + "/bearer-header.nix") { inherit pkgs; };
  keyDirectory =
    user: if user.my.kind == "nixos" then "/run/secrets/cli-auth" else user.my.secrets.stateDir;

  remote =
    {
      user,
      name,
      url,
      file,
    }:
    let
      declared = import (agents + "/${name}-server.nix") { config = user; };
    in
    {
      inherit url;
      keyFile = "${keyDirectory user}/${file}";
      claudeHeaders = bearer.claudeHeaders name declared;
      piAuthorization = bearer.piAuthorization name declared;
      declaredUrl = declared.url;
      declaredKeyFile = declared.keyFile;
    };

  servers =
    user:
    let
      installed =
        pname: lib.findFirst (package: (package.pname or "") == pname) null (user.home.packages or [ ]);
      decide = installed "decide";
      firecrawl = installed "firecrawl-local";
      installedFlutter = lib.findFirst (package: (package.meta.mainProgram or "") == "flutter") null (
        user.home.packages or [ ]
      );
      flutter = if installedFlutter == null then "/missing" else "${installedFlutter}";
    in
    {
      dart = {
        command = "${import ../../packages/dart-mcp-server.nix { inherit pkgs; }}/bin/dart-mcp-server";
        args = [
          "--dart-sdk"
          "${flutter}/bin/cache/dart-sdk"
          "--flutter-sdk"
          flutter
          "--enable"
          "flutter_app_lifecycle"
        ];
      };
      decide = if decide == null then "/missing/bin/decide-mcp" else "${decide}/bin/decide-mcp";
      firecrawl =
        if firecrawl == null then "/missing/bin/firecrawl-local" else "${firecrawl}/bin/firecrawl-local";
      exa = remote {
        inherit user;
        name = "exa";
        url = "https://mcp.exa.ai/mcp";
        file = "exa_api_key";
      };
      context7 = remote {
        inherit user;
        name = "context7";
        url = "https://mcp.context7.com/mcp";
        file = "context7_api_key";
      };
    };
in
{
  inherit servers;

  helperChecks =
    entry:
    let
      declared = servers entry.user;
      check =
        name: server:
        let
          label = "${name} on ${entry.name}";
        in
        ''
          if [ ${lib.escapeShellArg server.declaredUrl} != ${lib.escapeShellArg server.url} ] \
            || [ ${lib.escapeShellArg server.declaredKeyFile} != ${lib.escapeShellArg server.keyFile} ]; then
            echo '${label}: the server definition does not name ${server.url} and ${server.keyFile}' >&2
            failed=1
          fi
          ${script {
            inherit label;
            inherit (server) keyFile;
            path = server.claudeHeaders;
            missing = "{}";
            present = ''{"Authorization":"Bearer FAKE-KEY-1"}'';
            other = ''{"Authorization":"Bearer FAKE-KEY-2"}'';
          }}
          ${script {
            inherit label;
            inherit (server) keyFile;
            path = server.piAuthorization;
            missing = "Bearer ";
            present = "Bearer FAKE-KEY-1";
            other = "Bearer FAKE-KEY-2";
          }}
        '';
      # Runs a copy of the script with its key file redirected into a scratch
      # directory, so the run reads what the test writes and nothing else.
      script =
        {
          label,
          keyFile,
          path,
          missing,
          present,
          other,
        }:
        ''
          if ! [ -x ${path} ]; then
            echo '${label}: ${path} is not an executable script' >&2
            failed=1
          elif ! grep -qF -- ${lib.escapeShellArg keyFile} ${path}; then
            echo '${label}: ${path} does not read ${keyFile}' >&2
            failed=1
          else
            scratch=$(mktemp -d)
            sed 's|${keyFile}|'"$scratch/key"'|g' ${path} > "$scratch/run"
            run() { bash "$scratch/run" 2>"$scratch/stderr" | tr -d '\n'; }
            expect() {
              if [ "$(run)" != "$1" ] || [ -s "$scratch/stderr" ]; then
                echo "${label}: ${path} with $2 printed '$(run)' and '$(cat "$scratch/stderr")' on standard error, want '$1'" >&2
                failed=1
              fi
            }
            expect ${lib.escapeShellArg missing} 'no key file'
            : > "$scratch/key"
            expect ${lib.escapeShellArg missing} 'an empty key file'
            printf 'FAKE-KEY-1\n' > "$scratch/key"
            expect ${lib.escapeShellArg present} 'a key file'
            printf 'FAKE-KEY-2' > "$scratch/key"
            expect ${lib.escapeShellArg other} 'a second key'
            rm -rf "$scratch"
          fi
        '';
    in
    ''
      ${check "exa" declared.exa}
      ${check "context7" declared.context7}
    '';
}
