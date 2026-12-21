# Store-path scripts that build `Authorization: Bearer <key>` from a key file
# each time a harness connects, so the key is never in the store, a
# configuration file, or a process argument. A missing or empty file makes
# an anonymous request, which Exa and Context7 both accept. The scripts
# print nothing to standard error.
#
#   bearer = import ./bearer-header.nix { inherit pkgs; };
#   bearer.claudeHeaders "exa" server   # prints {"Authorization":"Bearer …"} or {}
#                                       # (Claude Code's headersHelper and Codex's http_headers_helper)
#   bearer.piAuthorization "exa" server # prints Bearer …
{ pkgs }:
let
  inherit (pkgs) lib;
in
{
  # Claude Code's headersHelper prints a JSON object of headers.
  claudeHeaders =
    name:
    { keyFile, ... }:
    pkgs.writeShellScript "${name}-mcp-headers" ''
      set -eu
      if [ -r ${lib.escapeShellArg keyFile} ]; then
        exec ${pkgs.jq}/bin/jq -Rsc \
          'gsub("^\\s+|\\s+$"; "") | if . == "" then {} else {Authorization: ("Bearer " + .)} end' \
          < ${lib.escapeShellArg keyFile}
      fi
      echo '{}'
    '';

  # Pi runs `!command` for a header value and fails the connection on empty
  # output, so a missing key prints a bare `Bearer`, which both services read
  # as anonymous.
  piAuthorization =
    name:
    { keyFile, ... }:
    pkgs.writeShellScript "${name}-mcp-authorization" ''
      set -eu
      key=
      if [ -r ${lib.escapeShellArg keyFile} ]; then
        key=$(<${lib.escapeShellArg keyFile})
      fi
      printf 'Bearer %s\n' "$key"
    '';
}
