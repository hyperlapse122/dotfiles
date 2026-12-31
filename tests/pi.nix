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
    and a stale edit of a declared server, the merge restores the edited one and
    keeps the hand-added server and the top-level keys. The merger runs with
    an ownership ledger, and a merger refusal fails the activation. The
    expected entries come from this file, with the store paths of the header
    scripts named by tests/lib/mcp-servers.nix.
  - exa and context7 are http servers whose Authorization header is a `!`
    command, the whole value, and no key is in the document. Each script reads
    the host's published key file, prints `Bearer <key>` or a bare `Bearer`
    when the key is missing or empty, and prints nothing to standard error.
  - The figma entry keeps `callbackPort` inside `oauth`. pi's HTTP entry takes
    no such key and pi keeps unknown keys silently, so a misplaced one still
    loads and only shows up at sign-in, as a random port the registered
    redirect URI does not match.
  - `home.activation.piModels` merges the Synthetic provider into
    ~/.pi/agent/models.json with a ledger and keeps a provider added by hand.
    Its models are the rows of home/h82/agents/synthetic-catalog.json except
    the syn:* and infinite:* aliases, rendered here independently of pi.nix.
    A synthetic entry an earlier switch wrote is replaced whole, so a model
    gone from the snapshot leaves the file.
  - `home.activation.piAuth` replaces ~/.pi/agent/auth.json whole with a
    read-only `synthetic` entry and an `opencode-go` entry whose `!command`s
    print the host's published synthetic_api_key and opencode_go_api_key, and
    does nothing on a dry run
    (tests/pi-auth-activation.py runs the block).
  - The pstack package port.nix derives is linked, and so is each of its agent
    files under ~/.pi/agent/agents. The model sheet is validated against the
    Synthetic snapshot and those files: every role line the skills read must be
    present, and every alias a role names must have an agent file per type that
    runs a model and effort the snapshot serves.
  - `home.activation.piSettings` exists, runs after installPackages, and
    re-applies the session default model (the opus-tier model) and effort
    and the bash this package set carries, and replaces enabledModels with
    the listed Synthetic models, dropping a saved entry for a removed provider
    (the declaration is checked against a seed with divergent values, with
    the store path of the declared document it actually passes).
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
  modelsFile = ".pi/agent/models.json";
  authFile = ".pi/agent/auth.json";
  settingsFile = ".pi/agent/settings.json";
  agents = ../home/h82/agents;
  defaultModel = "hf:deepseek-ai/DeepSeek-V4.1-Flash-1214";
  pstack = import ../home/h82/agents/pstack {
    inherit pkgs;
    inherit (self) inputs;
  };
  pstackSheet = pkgs.writeText "pi-pstack-sheet.md" pstack.pi.sheet;
  # What an earlier generation declared for the port this package replaced.
  pstackPrefix = "git:github.com/michael-denyer/pstack-claude";
  pstackPath = ".local/share/agent-plugins/pi-pstack";

  # pi lists every snapshot row except the syn:* and infinite:* aliases,
  # offering each advertised effort under the pi level of the same name.
  catalogRows =
    (builtins.fromJSON (builtins.readFile ../home/h82/agents/synthetic-catalog.json)).data;
  listedRows = lib.filter (
    row: builtins.substring 0 4 row.id != "syn:" && builtins.substring 0 9 row.id != "infinite:"
  ) catalogRows;
  synthetic = {
    name = "Synthetic";
    baseUrl = "https://api.synthetic.new/openai/v1";
    api = "openai-completions";
    models = map (
      row:
      let
        offered = lib.filter (level: level != "none") (row.efforts or [ ]);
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
        reasoning = offered != [ ];
      }
      // lib.optionalAttrs (offered != [ ]) {
        thinkingLevelMap = {
          minimal = null;
          low = if lib.elem "low" offered then "low" else null;
          medium = if lib.elem "medium" offered then "medium" else null;
          high = if lib.elem "high" offered then "high" else null;
          xhigh = if lib.elem "xhigh" offered then "xhigh" else null;
          max = if lib.elem "max" offered then "max" else null;
        };
      }
    ) listedRows;
  };
  # A provider added by hand beside the declared one, and a synthetic entry
  # an earlier switch wrote: a model since gone from the snapshot and an edit
  # by hand must both leave, because the merge replaces the whole provider.
  modelsSeed = {
    providers.ollama = {
      baseUrl = "http://localhost:11434/v1";
      api = "openai-completions";
      models = [ { id = "local"; } ];
    };
    providers.synthetic = synthetic // {
      models = synthetic.models ++ [ { id = "hf:retired/Model"; } ];
      authHeader = true;
    };
  };

  servers = known: {
    fff = {
      type = "stdio";
      command = "${pkgs.fff-mcp}/bin/fff-mcp";
      args = [ "--no-update-check" ];
      exposure = "direct";
    };
    simlock = {
      type = "stdio";
      command = "${import ../packages/simlock.nix { inherit pkgs; }}/bin/simlock";
      args = [ "mcp" ];
    };
    dart = {
      type = "stdio";
      inherit (known.dart) command args;
    };
    decide = {
      type = "stdio";
      command = known.decide;
    };
    firecrawl = {
      type = "stdio";
      command = known.firecrawl;
      args = [ "mcp" ];
      env.FIRECRAWL_CLOUD = "off";
      toolExposure = {
        firecrawl_scrape = "direct";
        firecrawl_map = "direct";
        firecrawl_crawl = "direct";
      };
    };
    deft = {
      type = "http";
      url = "https://usedeft.dev/mcp";
      toolExposure = {
        search_skills = "direct";
        get_skill = "direct";
      };
    };
    elevenlabs = {
      type = "http";
      url = "https://api.elevenlabs.io/v1/mcp";
    };
    jpi-brain = {
      type = "http";
      url = "https://brain.jpi.app/mcp";
    };
    exa = {
      type = "http";
      url = known.exa.url;
      headers.Authorization = "!${known.exa.piAuthorization}";
      toolExposure = {
        web_search_exa = "direct";
        web_fetch_exa = "direct";
      };
    };
    context7 = {
      type = "http";
      url = known.context7.url;
      headers.Authorization = "!${known.context7.piAuthorization}";
    };
    figma = {
      type = "http";
      url = "https://mcp.figma.com/mcp";
      oauth = {
        clientId = "tt83eqo3B7IaFvOM6rP5t3";
        clientSecret = "!${pkgs.coreutils}/bin/cat ${known.keyDirectory}/figma_mcp_client_secret";
        callbackPort = 8765;
      };
    };
  };

  # The declared settings for the root session, the opus-tier model at high.
  # Computed here, outside the module, so the run is independent of pi.nix.
  piSettingsDeclared = {
    set.defaultProjectTrust = "always";
    set.defaultModel = defaultModel;
    set.defaultProvider = "synthetic";
    set.defaultThinkingLevel = "high";
    set.shellPath = "${pkgs.bash}/bin/bash";
    own.enabledModels = map (model: "synthetic/${model.id}") synthetic.models;
    prefixEntries = [
      {
        path = [ "packages" ];
        prefix = pstackPrefix;
        value = null;
      }
      {
        path = [ "packages" ];
        prefix = "~/${pstackPath}/";
        value = "~/${pstackPath}/";
      }
    ];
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
      known = mcp.servers userConfig // {
        inherit keyDirectory;
      };
      activation = userConfig.home.activation.piMcp or null;
      script = if activation == null then "" else (activation.data or "");
      runsAfterPackages = lib.elem "installPackages" (
        if activation == null then [ ] else (activation.after or [ ])
      );
      targets = map (file: file.target or "") (lib.attrValues (userConfig.home.file or { }));
      targeted = lib.elem mcpFile targets;
      home = userConfig.home.homeDirectory or "";
      models = userConfig.home.activation.piModels or null;
      auth = userConfig.home.activation.piAuth or null;
      settings = userConfig.home.activation.piSettings or null;
      after = activation: lib.elem "installPackages" (activation.after or [ ]);
      keyDirectory =
        if userConfig.my.kind == "nixos" then "/run/secrets/cli-auth" else userConfig.my.secrets.stateDir;
      # Spelled out here because the comparison below only proves the module
      # and this file agree; a key in the wrong attribute loads anyway.
      figmaShape =
        lib.attrNames (servers known).figma == [
          "oauth"
          "type"
          "url"
        ]
        &&
          lib.attrNames (servers known).figma.oauth == [
            "callbackPort"
            "clientId"
            "clientSecret"
          ];
    in
    ''
      ${mcp.helperChecks entry}
      ${lib.optionalString (!figmaShape) ''
        echo 'the figma entry must keep callbackPort inside oauth on ${hostName}' >&2
        failed=1
      ''}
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
      ${
        if models == null || !(after models) then
          ''
            echo 'home.activation.piModels must exist and run after installPackages on ${hostName}' >&2
            failed=1
          ''
        else
          ''
            if ! grep -qF -- '--ledger' <<<${esc models.data}; then
              echo 'the piModels activation script must pass an ownership ledger on ${hostName}' >&2
              failed=1
            fi
            ${executeActivation {
              script = models.data;
              inherit home;
              contract = {
                file = modelsFile;
                declared.ownEntries = [
                  {
                    path = [ "providers" ];
                    entries = { inherit synthetic; };
                  }
                ];
                seed = modelsSeed;
                expected.providers = modelsSeed.providers // {
                  inherit synthetic;
                };
              };
            }}
          ''
      }
      ${
        if auth == null || !(after auth) then
          ''
            echo 'home.activation.piAuth must exist and run after installPackages on ${hostName}' >&2
            failed=1
          ''
        else
          ''
            if ! python3 ${./pi-auth-activation.py} ${
              lib.escapeShellArgs [
                (toString (pkgs.writeText "pi-auth-block.sh" auth.data))
                home
                keyDirectory
                "${pkgs.bash}/bin/bash"
              ]
            }; then
              echo 'the piAuth activation did not replace auth.json as expected on ${hostName}' >&2
              failed=1
            fi
          ''
      }
      if [ ${
        esc (lib.boolToString (lib.elem authFile targets || lib.elem modelsFile targets))
      } != false ]; then
        echo 'Home Manager must not target ~/${authFile} or ~/${modelsFile} on ${hostName}; pi locks and writes them' >&2
        failed=1
      fi
      ${lib.optionalString
        (toString (userConfig.home.file.${pstackPath}.source or "") != toString pstack.pi.package)
        ''
          echo 'pi must link the derived pstack package on ${hostName}' >&2
          failed=1
        ''
      }
      ${lib.optionalString (settings == null) ''
        echo 'missing home.activation.piSettings on ${hostName}' >&2
        failed=1
      ''}
      ${lib.optionalString (settings != null) ''
        if [ ${esc (lib.boolToString (lib.elem "installPackages" (settings.after or [ ])))} != true ]; then
          echo 'home.activation.piSettings must run after installPackages on ${hostName}' >&2
          failed=1
        fi
        ${executeActivation {
          script = if settings == null then "" else (settings.data or "");
          home = userConfig.home.homeDirectory or "";
          contract = {
            file = settingsFile;
            declared = piSettingsDeclared;
            expected =
              piSettingsDeclared.set
              // piSettingsDeclared.own
              // {
                activationUnmanaged = "keep";
                packages = [
                  "npm:other"
                  "~/${pstackPath}/"
                ];
              };
            # A list an earlier Pi saved, naming a provider since removed.
            seed = {
              activationUnmanaged = "keep";
              defaultModel = "divergent";
              packages = [
                pstackPrefix
                "${pstackPrefix}@old"
                "npm:other"
              ];
              enabledModels = [
                "anthropic/claude-opus-4-5"
                "ollama/pi-qwen3:4b-instruct-32k"
              ];
            };
          };
        }}
      ''}
      ${lib.concatMapStrings (
        name:
        lib.optionalString
          (
            toString (userConfig.home.file.".pi/agent/agents/${name}.md".source or "")
            != "${pstack.pi.package}/agents/${name}.md"
          )
          ''
            echo 'pi does not get the pstack agent ${name} on ${hostName}' >&2
            failed=1
          ''
      ) pstack.pi.agentNames}
    '';

  userEntries = if entries == null then configurations.userEntries else entries;
in
pkgs.runCommand "pi-tests"
  {
    nativeBuildInputs = [
      pkgs.diffutils
      pkgs.python3
    ];
  }
  ''
      ${lib.optionalString (entries == null) configurations.guard}
      failed=0

      if ! python3 ${./pi-pstack-models.py} ${pstackSheet} ${pstack.pi.package}/agents ${
        agents + "/synthetic-catalog.json"
      }; then
        echo 'the pstack model sheet does not match the Synthetic catalog' >&2
        failed=1
      fi

      ${lib.optionalString (listedRows == [ ] || lib.length listedRows == lib.length catalogRows) ''
        echo 'the Synthetic snapshot must list models besides the aliases, and some aliases' >&2
        failed=1
      ''}
    ${lib.concatMapStringsSep "\n" assertUser userEntries}

      if [ "$failed" != "0" ]; then
        exit 1
      fi

      touch $out
  ''
