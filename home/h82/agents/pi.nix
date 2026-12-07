{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  tools = import ../../../packages/agent-tools.nix { inherit pkgs; };
  merger = "${tools.agentSettings}/bin/agent-settings";
  settingsFile = "${config.home.homeDirectory}/.pi/agent/settings.json";
  mcpFile = "${config.home.homeDirectory}/.pi/agent/mcp.json";
  mcpLedger = "${config.home.homeDirectory}/.pi/agent/mcp-ownership.json";

  # The same pstack pin the claude harness carries, so pi loads the
  # tree the other harnesses do. The spec names the revision the tag is
  # expected to point at rather than the mutable tag itself; the agent-plugins
  # check compares that revision against what flake.lock resolved, so a moved
  # upstream tag fails a check instead of arriving as a drift.
  pins = import ./agent-plugin-pins.nix;
  pstack = pins.pstack;
  pstackPrefix = "git:github.com/${pstack.upstream}";
  pstackSpec = "${pstackPrefix}@${pstack.expectedRev}";

  declared = pkgs.writeText "pi-declared-settings.json" (
    builtins.toJSON {
      # Trust every project without prompting. A decision already saved in
      # trust.json still takes precedence over this fallback.
      set.defaultProjectTrust = "always";
      # The prefix drops every earlier pstack entry -- the mutable ref a manual
      # `pi install` left behind -- and appends the pinned spec, so a bump
      # replaces the entry rather than joining a second one.
      prefixEntries = [
        {
          path = [ "packages" ];
          prefix = pstackPrefix;
          value = pstackSpec;
        }
      ];
    }
  );

  fff = import ./fff-server.nix { inherit pkgs; };
  decide = import ./decide-server.nix { inherit config pkgs; };
  deft = import ./deft-server.nix;
  exa = import ./exa-server.nix { inherit config; };
  context7 = import ./context7-server.nix { inherit config; };
  bearer = import ./bearer-header.nix { inherit pkgs; };

  # Pi reads user-level MCP servers from mcp.json's top-level mcpServers, in
  # the shape Claude Code uses. ownEntries upserts only the servers named here
  # and leaves the ones added by hand or by `pi mcp add`.
  declaredMcp = pkgs.writeText "pi-declared-mcp.json" (
    builtins.toJSON {
      ownEntries = [
        {
          path = [ "mcpServers" ];
          entries.fff = {
            type = "stdio";
            inherit (fff) command args;
          };
          entries.decide = {
            type = "stdio";
            inherit (decide) command;
          };
          entries.deft = {
            type = "http";
            inherit (deft) url;
          };
          # Pi runs a `!command` header value at each connection; the command
          # prints the Authorization value from the key file.
          entries.exa = {
            type = "http";
            inherit (exa) url;
            headers.Authorization = "!${bearer.piAuthorization "exa" exa}";
          };
          entries.context7 = {
            type = "http";
            inherit (context7) url;
            headers.Authorization = "!${bearer.piAuthorization "context7" context7}";
          };
        }
      ];
    }
  );
in
{
  home.packages = [ inputs.pi.packages.${pkgs.system}.pi ];

  # Pi rewrites its own settings.json (`pi install`, saved preferences), so a
  # store link would block those writes; activation assigns the declared keys
  # and leaves the rest as pi wrote it. A failed merge stops the switch.
  home.activation.piSettings = lib.hm.dag.entryAfter [ "installPackages" ] ''
    if [[ ! -v DRY_RUN ]]; then
      ${merger} --label pi \
        --settings ${lib.escapeShellArg settingsFile} \
        --declared ${declared}
    fi
  '';

  # Pi rewrites mcp.json too (exposure and enabled state from /mcp), so this
  # merge assigns only the declared servers. Its own entry, so a refusal names
  # the file, with the ordering of piSettings.
  home.activation.piMcp = lib.hm.dag.entryAfter [ "installPackages" ] ''
    if [[ ! -v DRY_RUN ]]; then
      ${merger} --label 'pi MCP' \
        --settings ${lib.escapeShellArg mcpFile} \
        --declared ${declaredMcp} \
        --ledger ${lib.escapeShellArg mcpLedger}
    fi
  '';
}
