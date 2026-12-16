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
  modelsFile = "${config.home.homeDirectory}/.pi/agent/models.json";
  modelsLedger = "${config.home.homeDirectory}/.pi/agent/models-ownership.json";
  authFile = "${config.home.homeDirectory}/.pi/agent/auth.json";
  keyDirectory = import ../security/cli-auth-directory.nix config.my;

  # The same pstack pin the claude harness carries, so pi loads the
  # tree the other harnesses do. The spec names the revision the tag is
  # expected to point at rather than the mutable tag itself; the agent-plugins
  # check compares that revision against what flake.lock resolved, so a moved
  # upstream tag fails a check instead of arriving as a drift.
  pins = import ./agent-plugin-pins.nix;
  pstack = pins.pstack;
  pstackPrefix = "git:github.com/${pstack.upstream}";
  pstackSpec = "${pstackPrefix}@${pstack.expectedRev}";

  # Per-role pstack model choices, written into the sheet the extension reads.
  # Pi never rewrites the sheet, so a store symlink is safe here unlike
  # settings.json; piModels.path is the one home-directory path this module links.
  pstackModels = import ./pi/pstack-models.nix;
  pstackSheet = pkgs.writeText "pstack-models.md" pstackModels.text;

  declared = pkgs.writeText "pi-declared-settings.json" (
    builtins.toJSON {
      # Trust every project without prompting. A decision already saved in
      # trust.json still takes precedence over this fallback.
      set.defaultProjectTrust = "always";
      # The root session runs the opus-tier model at high, the effort the
      # sonnet roles run at. It is not the sonnet model: that one (Ergo) takes
      # no image input, and the session is where screenshots get pasted. pi
      # has no #variant on its default-model setting, so the effort belongs
      # here, beside defaultModel.
      set.defaultModel = lib.removePrefix "synthetic/" pstackModels.piModels.opus;
      set.defaultProvider = "synthetic";
      set.defaultThinkingLevel = "high";
      # The bash this package set carries, on both hosts. Pi saves whatever
      # shell it found at its first start, and on NixOS that value is a store
      # path garbage collection can remove, which leaves every shell tool
      # failing. Declaring it repoints the setting at each switch.
      set.shellPath = "${pkgs.bash}/bin/bash";
      # Startup selection and model cycling follow the declared Synthetic
      # catalog. Pi saves whatever list `/scoped-models` last chose, so a model
      # or provider removed here would otherwise stay listed and warn at startup.
      own.enabledModels = map (model: "synthetic/${model.id}") syntheticModels;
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
  jpiBrain = import ./jpi-brain-server.nix;
  secondBrain = import ./second-brain-server.nix;
  exa = import ./exa-server.nix { inherit config; };
  context7 = import ./context7-server.nix { inherit config; };
  figma = import ./figma-server.nix { inherit config; };
  firecrawl = import ./firecrawl-server.nix { inherit config pkgs; };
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
            exposure = "direct";
          };
          entries.decide = {
            type = "stdio";
            inherit (decide) command;
          };
          entries.firecrawl = {
            type = "stdio";
            inherit (firecrawl) command args env;
            toolExposure = {
              firecrawl_scrape = "direct";
              firecrawl_map = "direct";
              firecrawl_crawl = "direct";
            };
          };
          entries.deft = {
            type = "http";
            inherit (deft) url;
          };
          # No Authorization header, so the harness signs in with OAuth.
          entries.jpi-brain = {
            type = "http";
            inherit (jpiBrain) url;
          };
          # No Authorization header either, so OAuth again, for the memory store
          # the shared instructions use.
          # direct exposure declares its tools to the model instead of reaching
          # them through codemode.
          entries.second-brain = {
            type = "http";
            inherit (secondBrain) url;
            exposure = "direct";
          };
          # Pi runs a `!command` header value at each connection; the command
          # prints the Authorization value from the key file.
          entries.exa = {
            type = "http";
            inherit (exa) url;
            headers.Authorization = "!${bearer.piAuthorization "exa" exa}";
            toolExposure = {
              web_search_exa = "direct";
              web_fetch_exa = "direct";
            };
          };
          entries.context7 = {
            type = "http";
            inherit (context7) url;
            headers.Authorization = "!${bearer.piAuthorization "context7" context7}";
          };
          # Pi's schema runs clientSecret as a `!command` but takes clientId as
          # a literal only; figma-server.nix holds the "Codex" registration.
          # callbackPort belongs to oauth: an HTTP entry rejects other keys.
          entries.figma = {
            type = "http";
            inherit (figma) url;
            oauth = {
              inherit (figma) clientId callbackPort;
              clientSecret = "!${pkgs.coreutils}/bin/cat ${lib.escapeShellArg figma.clientSecretFile}";
            };
          };
        }
      ];
    }
  );

  # Synthetic speaks the OpenAI Chat Completions API. Its models come from a
  # snapshot of Synthetic's public catalog that the scheduled workflow
  # refreshes (scripts/synthetic-models-watch). The syn:* and infinite:* rows
  # are aliases of other rows, so pi does not list them. The merge replaces
  # the whole provider, so a model gone from the snapshot leaves models.json at
  # the next switch. Each advertised effort level is
  # offered under the pi level of the same name and the rest are hidden.
  thinkingLevels = [
    "minimal"
    "low"
    "medium"
    "high"
    "xhigh"
    "max"
  ];
  aliasPrefixes = [
    "syn:"
    "infinite:"
  ];
  renderSyntheticModel =
    row:
    let
      efforts = lib.remove "none" (row.efforts or [ ]);
    in
    {
      inherit (row)
        id
        name
        input
        cost
        ;
      contextWindow = row.contextLength;
      maxTokens = row.maxOutput;
      reasoning = efforts != [ ];
    }
    // lib.optionalAttrs (efforts != [ ]) {
      thinkingLevelMap = lib.genAttrs thinkingLevels (
        level: if lib.elem level efforts then level else null
      );
    };
  syntheticModels = map renderSyntheticModel (
    lib.filter (row: !lib.any (alias: lib.hasPrefix alias row.id) aliasPrefixes)
      (builtins.fromJSON (builtins.readFile ./synthetic-catalog.json)).data
  );
  declaredModels = pkgs.writeText "pi-declared-models.json" (
    builtins.toJSON {
      ownEntries = [
        {
          path = [ "providers" ];
          entries.synthetic = {
            name = "Synthetic";
            baseUrl = "https://api.synthetic.new/openai/v1";
            api = "openai-completions";
            models = syntheticModels;
          };
        }
      ];
    }
  );

  # The whole of auth.json. Each key is a command pi runs when it first needs
  # the key, so neither this store file nor auth.json holds a secret.
  # opencode-go is pi's built-in OpenCode Go provider, which brings its own
  # model list, so models.json declares nothing for it.
  apiKeyFromFile = field: {
    type = "api_key";
    key = "!${pkgs.coreutils}/bin/cat ${lib.escapeShellArg "${keyDirectory}/${field}"}";
  };
  declaredAuth = pkgs.writeText "pi-auth.json" (
    builtins.toJSON {
      synthetic = apiKeyFromFile "synthetic_api_key";
      opencode-go = apiKeyFromFile "opencode_go_api_key";
    }
  );
in
{
  home.packages = [ inputs.pi.packages.${pkgs.system}.pi ];

  # The pstack sheet is read, never written, by the extension, so a store
  # link is safe here.
  home.file.${pstackModels.path}.source = pstackSheet;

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

  # Pi does not rewrite models.json, but a provider added by hand stays, so
  # this merge owns only the synthetic entry.
  home.activation.piModels = lib.hm.dag.entryAfter [ "installPackages" ] ''
    if [[ ! -v DRY_RUN ]]; then
      ${merger} --label 'pi models' \
        --settings ${lib.escapeShellArg modelsFile} \
        --declared ${declaredModels} \
        --ledger ${lib.escapeShellArg modelsLedger}
    fi
  '';

  # auth.json is replaced whole at every switch, so a credential saved by
  # `/login` leaves at the next switch. Pi locks the resolved path and writes in
  # place, so a store link would break it; the copy is read-only instead, and a
  # `/login` or `/logout` fails rather than writing what the switch discards.
  # The rename keeps a running pi from reading a partial file.
  home.activation.piAuth = lib.hm.dag.entryAfter [ "installPackages" ] ''
    if [[ ! -v DRY_RUN ]]; then
      ${pkgs.coreutils}/bin/mkdir -p -m 0700 ${lib.escapeShellArg (dirOf authFile)}
      piAuthStaged=$(${pkgs.coreutils}/bin/mktemp ${lib.escapeShellArg "${authFile}.XXXXXX"})
      ${pkgs.coreutils}/bin/install -m 0400 ${declaredAuth} "$piAuthStaged"
      ${pkgs.coreutils}/bin/mv -fT "$piAuthStaged" ${lib.escapeShellArg authFile}
    fi
  '';
}
