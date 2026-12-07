/*
  Check interface:

    import ./tests/pi.nix { inherit pkgs self; }

  Asserts that pi's declared MCP servers reach user `h82` on every Home
  Manager user environment `tests/lib/configurations.nix` yields. Pi rewrites
  ~/.pi/agent/mcp.json from `/mcp`, so a store symlink cannot live there and
  activation merges the declared servers into it instead.

  Verifies, per configuration:
  - `home.activation.piMcp` exists, runs after installPackages, and no Home
    Manager file targets ~/.pi/agent/mcp.json.
  - Executed in a scratch HOME over a seed that holds a server added by hand
    and a stale edit of a declared server, the merge writes the same five
    servers as Claude Code and OpenCode (fff, decide, deft, exa, context7),
    restores the edited one, and keeps the hand-added server and the
    top-level keys. The merger runs with an ownership ledger, and a merger
    refusal fails the activation. The expected entries come from this file,
    with the store paths of the header scripts named by tests/lib/mcp-servers.nix.
  - exa and context7 are http servers whose Authorization header is a `!`
    command, the whole value, and no key is in the document. Each script reads
    the host's published key file, prints `Bearer <key>` or a bare `Bearer`
    when the key is missing or empty, and prints nothing to standard error.
*/
{
  pkgs,
  self,
  entries ? null,
}:
let
  inherit (pkgs) lib;
  configurations = import ./lib/configurations.nix { inherit pkgs self; };
  executeActivation = import ./lib/agent-activation.nix { inherit pkgs; };
  mcp = import ./lib/mcp-servers.nix { inherit pkgs lib; };
  esc = value: lib.escapeShellArg (toString value);
  mcpFile = ".pi/agent/mcp.json";

  servers = known: {
    fff = {
      type = "stdio";
      command = "${pkgs.fff-mcp}/bin/fff-mcp";
      args = [ "--no-update-check" ];
    };
    decide = {
      type = "stdio";
      command = known.decide;
    };
    deft = {
      type = "http";
      url = "https://usedeft.dev/mcp";
    };
    exa = {
      type = "http";
      url = known.exa.url;
      headers.Authorization = "!${known.exa.piAuthorization}";
    };
    context7 = {
      type = "http";
      url = known.context7.url;
      headers.Authorization = "!${known.context7.piAuthorization}";
    };
  };

  # A server added with `pi mcp add`, and a key beside the servers.
  handAdded = {
    command = "other";
    args = [ "--serve" ];
  };

  seed = {
    "$schema" = "https://pi.dev/schemas/mcp.schema.json";
    autoEnableCodemode = false;
    mcpServers = {
      other = handAdded;
      exa = {
        command = "/stale/exa";
        enabled = false;
      };
    };
  };

  assertUser =
    entry:
    let
      userConfig = entry.user;
      hostName = entry.name;
      known = mcp.servers userConfig;
      activation = userConfig.home.activation.piMcp or null;
      script = if activation == null then "" else (activation.data or "");
      runsAfterPackages = lib.elem "installPackages" (
        if activation == null then [ ] else (activation.after or [ ])
      );
      targeted = lib.any (file: (file.target or "") == mcpFile) (
        lib.attrValues (userConfig.home.file or { })
      );
    in
    ''
      ${mcp.helperChecks entry}
      ${lib.optionalString (activation == null) ''
        echo 'missing home.activation.piMcp on ${hostName}' >&2
        failed=1
      ''}
      ${lib.optionalString (activation != null) ''
        if [ ${esc (lib.boolToString runsAfterPackages)} != true ]; then
          echo 'home.activation.piMcp must run after installPackages on ${hostName}' >&2
          failed=1
        fi
        if printf '%s' ${esc script} | grep -v '^[[:space:]]*#' \
          | grep -E '(\|\|[[:space:]]*(true|:|echo)|;[[:space:]]*true|set \+e)' >/dev/null; then
          echo 'the piMcp activation script must not swallow the merger exit status on ${hostName}' >&2
          failed=1
        fi
        if ! grep -qF -- '--ledger' <<<${esc script}; then
          echo 'the piMcp activation script must pass an ownership ledger on ${hostName}' >&2
          failed=1
        fi
        ${executeActivation {
          inherit script;
          home = userConfig.home.homeDirectory or "";
          contract = {
            file = mcpFile;
            declared.ownEntries = [
              {
                path = [ "mcpServers" ];
                entries = servers known;
              }
            ];
            inherit seed;
            expected = seed // {
              mcpServers = servers known // {
                other = handAdded;
              };
            };
          };
        }}
      ''}
      if [ ${esc (lib.boolToString targeted)} != false ]; then
        echo 'Home Manager must not target ~/${mcpFile} on ${hostName}; pi rewrites it' >&2
        failed=1
      fi
    '';

  userEntries = if entries == null then configurations.userEntries else entries;
in
pkgs.runCommand "pi-tests" { nativeBuildInputs = [ pkgs.diffutils ]; } ''
  ${lib.optionalString (entries == null) configurations.guard}
  failed=0

  ${lib.concatMapStringsSep "\n" assertUser userEntries}

  if [ "$failed" != "0" ]; then
    exit 1
  fi

  touch $out
''
