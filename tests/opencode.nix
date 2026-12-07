/*
  Check interface:

    import ./tests/opencode.nix { inherit pkgs self; }

  Asserts that the OpenCode harness reaches user `h82` on every host this
  flake declares, from what each activation block does rather than from its
  text alone.

  Verifies, per Home Manager user environment:
  - `opencode` is in user packages as the package this flake builds, at the
    version `packages/opencode-release.json` pins, beside the
    `opencode-serving-model` helper.
  - `opencodeSettings` runs after installPackages, and no Home Manager file
    targets ~/.config/opencode/opencode.json, which OpenCode rewrites.
  - Applied in a scratch HOME over a seed that holds the owner's unpinned
    retired Compound Engineering plugin entry, another plugin, a user key, and a
    user model, the merge sets `update` to `disable`, `shell` to Nix Bash, and
    the root model to `opencode-go/minimax-m4`,
    owns `policies` so OpenCode Go is the only usable provider,
    drops the Compound Engineering entry, leaves one pinned pstack entry beside
    the other plugin, writes every model of the Go
    snapshot, declares no Synthetic or Anthropic model and creates no
    Anthropic path, and keeps the user's key and models. Running the activation
    in the scratch HOME also proves the merger is aimed at that file and that a
    merger refusal fails the activation. The expected Go rows are computed here
    from the raw snapshot, not from the module.
  - `opencodePlugin` runs after the settings. Executed against a recording
    stub, it passes exactly `plugin add <pinned spec>` for each plugin, does
    nothing on a dry run, and warns without failing when an install fails.
  - The pstack model sheet is linked at ~/.config/opencode/pstack-models.md and
    named by the instructions array. Its role lines name only chat models the
    OpenCode Go snapshot still serves, carry only effort variants the snapshot
    advertises, and leave the pstack session hook on. A user's other
    instruction paths survive the merge.
  - `opencodeAuth` exists on production outputs and not on bootstrap ones and
    runs after the settings (and after secret publication on macOS). Executed
    against a recording stub, it passes the managed binary and the published
    key file of each integration, does nothing on a dry run, and fails when the
    sync fails. No key text appears in it.

  Every lookup carries an `or` fallback and every conditional block sits behind
  `lib.optionalString`, so a removed declaration fails inside the builder
  rather than during evaluation.

  The builder collects every failure instead of exiting at the first.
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

  esc = value: lib.escapeShellArg (toString value);
  mcp = import ./lib/mcp-servers.nix { inherit pkgs lib; };

  opencode = import ../packages/opencode.nix { inherit pkgs; };
  pinnedVersion = (builtins.fromJSON (builtins.readFile ../packages/opencode-release.json)).version;
  settingsFile = ".config/opencode/opencode.json";

  agents = ../home/h82/agents;
  goRows = (builtins.fromJSON (builtins.readFile (agents + "/opencode-go-catalog.json"))).data;
  pins = import (agents + "/agent-plugin-pins.nix");
  sheetTarget = (import (agents + "/opencode/pstack-models.nix")).path;
  defaultModel = "opencode-go/minimax-m4";

  expectedGo = builtins.listToAttrs (
    map (row: {
      name = row.id;
      value = {
        name = row.name;
        limit = {
          context = row.limit.context;
          output = row.limit.output;
        };
      }
      // lib.optionalAttrs (row ? cost) {
        cost = {
          input = row.cost.text.input.price;
          output = row.cost.text.output.price;
        }
        // lib.optionalAttrs (row.cost.text.input ? cache) {
          cache.read = row.cost.text.input.cache.read;
        };
      };
    }) goRows
  );

  authSync = "${
    (import ../packages/agent-tools.nix { inherit pkgs; }).opencodeAuthSync
  }/bin/opencode-auth-sync";

  # Runs an activation block against recording stubs for the tools it names.
  runBlock = mode: activation: home: expected: hostName: ''
    if ! python3 ${./opencode-activation.py} ${mode} ${
      pkgs.writeText "opencode-${mode}-block.sh" (activation.data or "")
    } ${esc home} ${opencode}/bin/opencode ${authSync} ${pkgs.writeText "opencode-${mode}-expected.json" (builtins.toJSON expected)}; then
      echo 'the opencode ${mode} activation did not run as expected on ${hostName}' >&2
      failed=1
    fi
  '';

  retiredPrefix = "compound-engineering@";
  pstackRepository = "pstack@git+https://github.com/${pins.pstack.upstream}";
  pstackSpec = "${pstackRepository}.git#${pins.pstack.expectedRev}";

  # The MCP servers, in OpenCode's own shape: a local server takes one command
  # array, a remote one a URL. fff, decide, and firecrawl run by their store
  # paths so a GUI or CLI session that lacks the login PATH still starts them.
  # decide's and firecrawl's paths are the ones the user's own package set
  # carries. exa and context7 are
  # remote servers whose Authorization header names the key file for OpenCode
  # to substitute when it reads the configuration, so the key is not in the
  # file.
  mcpServers = servers: {
    fff = {
      type = "local";
      command = [
        "${pkgs.fff-mcp}/bin/fff-mcp"
        "--no-update-check"
      ];
    };
    decide = {
      type = "local";
      command = [ servers.decide ];
    };
    firecrawl = {
      type = "local";
      command = [
        servers.firecrawl
        "mcp"
      ];
      environment.FIRECRAWL_CLOUD = "off";
    };
    deft = {
      type = "remote";
      url = "https://usedeft.dev/mcp";
      oauth = false;
    };
    exa = {
      type = "remote";
      url = servers.exa.url;
      oauth = false;
      headers.Authorization = "Bearer {file:${servers.exa.keyFile}}";
    };
    context7 = {
      type = "remote";
      url = servers.context7.url;
      oauth = false;
      headers.Authorization = "Bearer {file:${servers.context7.keyFile}}";
    };
  };

  # OpenCode applies the last matching rule, so only OpenCode Go stays usable.
  policies = [
    {
      action = "provider.use";
      resource = "*";
      effect = "deny";
    }
    {
      action = "provider.use";
      resource = "opencode-go";
      effect = "allow";
    }
  ];

  sheetPath = home: "${home}/${sheetTarget}";

  declared = home: servers: {
    set.update = "disable";
    set.shell = "${pkgs.bash}/bin/bash";
    set.model = defaultModel;
    own.policies = policies;
    prefixEntries = [
      {
        path = [ "plugins" ];
        prefix = pstackRepository;
        value = pstackSpec;
      }
      {
        path = [ "instructions" ];
        prefix = sheetPath home;
        value = sheetPath home;
      }
      {
        path = [ "plugins" ];
        prefix = retiredPrefix;
        value = null;
      }
    ];
    ownEntries = [
      {
        path = [
          "providers"
          "synthetic"
          "models"
        ];
        entries = { };
      }
      {
        path = [
          "providers"
          "opencode-go"
          "models"
        ];
        entries = expectedGo;
      }
      {
        path = [
          "providers"
          "anthropic"
          "models"
        ];
        entries = { };
      }
      {
        path = [
          "mcp"
          "servers"
        ];
        entries = mcpServers servers;
      }
    ];
  };

  # A server the owner added by hand, which must survive beside the declared ones.
  handAddedServer = {
    type = "local";
    command = [ "/home/owner/bin/my-mcp" ];
  };

  userModel = {
    name = "My own model";
    limit = {
      context = 1000;
      output = 100;
    };
  };

  seed = home: {
    update = "notify";
    shell = "/bin/zsh";
    # The session model the owner last picked, which the declaration resets.
    model = "opencode-go/deepseek-v4.1-flash";
    userKey = "keep me";
    # A user's own instruction path beside the declared sheet: the prefix
    # entry must keep it and leave one copy of the sheet path.
    instructions = [
      "~/owner-rules.md"
      (sheetPath home)
    ];
    plugins = [
      "${retiredPrefix}git+https://github.com/EveryInc/compound-engineering-plugin.git"
      "other-plugin@npm:other-plugin"
    ];
    providers = {
      synthetic.models = {
        "hf:moonshotai/Kimi-K3".name = "stale name";
        my-own-model = userModel;
      };
      custom.models.tiny.name = "Tiny";
    };
    # A declared server hand-edited, a hand-added server, and a key beside the
    # servers: the merge restores the first whole and leaves the others alone.
    mcp = {
      servers = {
        mine = handAddedServer;
        deft = {
          type = "remote";
          url = "https://stale.example/mcp";
          disabled = true;
        };
      };
      timeout = 5000;
    };
  };

  applied = home: servers: {
    update = "disable";
    shell = "${pkgs.bash}/bin/bash";
    model = defaultModel;
    inherit policies;
    userKey = "keep me";
    instructions = [
      "~/owner-rules.md"
      (sheetPath home)
    ];
    plugins = [
      "other-plugin@npm:other-plugin"
      pstackSpec
    ];
    providers = {
      synthetic.models = {
        "hf:moonshotai/Kimi-K3".name = "stale name";
        my-own-model = userModel;
      };
      opencode-go.models = expectedGo;
      custom.models.tiny.name = "Tiny";
    };
    mcp = {
      servers = mcpServers servers // {
        mine = handAddedServer;
      };
      timeout = 5000;
    };
  };

  assertHost =
    entry:
    let
      hostName = entry.name;
      userConfig = entry.user;
      home = userConfig.home.homeDirectory or "";
      activations = userConfig.home.activation or { };
      settings = activations.opencodeSettings or null;
      plugin = activations.opencodePlugin or null;
      auth = activations.opencodeAuth or null;
      scriptOf = activation: if activation == null then "" else (activation.data or "");
      afterOf = activation: if activation == null then [ ] else (activation.after or [ ]);
      package = lib.lists.findFirst (p: (p.pname or "") == "opencode") null (
        userConfig.home.packages or [ ]
      );
      servingModel = lib.any (p: (p.pname or "") == "opencode-serving-model") (
        userConfig.home.packages or [ ]
      );
      keyDirectory = userConfig.my.secrets.stateDir or "";
      targeted = lib.any (file: (file.target or "") == settingsFile) (
        lib.attrValues (userConfig.home.file or { })
      );
      sheetEntry = (userConfig.home.file or { }).${sheetTarget} or null;
      sheetSource = if sheetEntry == null then null else (sheetEntry.source or null);
      authExpected = entry.kind == "darwin" && !entry.bootstrap;
      servers = mcp.servers userConfig;
    in
    ''
      ${mcp.helperChecks entry}
      ${lib.optionalString (package == null) ''
        echo 'missing opencode in user packages on ${hostName}' >&2
        failed=1
      ''}
      ${lib.optionalString (!servingModel) ''
        echo 'missing opencode-serving-model in user packages on ${hostName}' >&2
        failed=1
      ''}
      ${lib.optionalString (package != null) ''
        if [ ${package} != ${opencode} ]; then
          echo "opencode on ${hostName} is ${package}, expected ${opencode}" >&2
          failed=1
        fi
        if [ ${esc (package.version or "")} != ${esc pinnedVersion} ]; then
          echo 'opencode on ${hostName} is not the pinned version ${pinnedVersion}' >&2
          failed=1
        fi
      ''}

      ${lib.optionalString (settings == null) ''
        echo 'missing home.activation.opencodeSettings on ${hostName}' >&2
        failed=1
      ''}
      ${lib.optionalString (settings != null) ''
        if [ ${esc (lib.boolToString (lib.elem "installPackages" (afterOf settings)))} != true ]; then
          echo 'opencodeSettings must run after installPackages on ${hostName}' >&2
          failed=1
        fi
        ${executeActivation {
          script = scriptOf settings;
          inherit home;
          contract = {
            file = settingsFile;
            declared = declared home servers;
            seed = seed home;
            expected = applied home servers;
          };
        }}
      ''}
      if [ ${esc (lib.boolToString targeted)} != false ]; then
        echo 'Home Manager must not target ~/${settingsFile} on ${hostName}; OpenCode rewrites it' >&2
        failed=1
      fi

      ${lib.optionalString (sheetSource == null) ''
        echo 'missing ${sheetTarget} link on ${hostName}' >&2
        failed=1
      ''}
      ${lib.optionalString (sheetSource != null) ''
        if ! python3 ${./opencode-pstack-models.py} ${sheetSource} ${
          agents + "/opencode-go-catalog.json"
        } ${lib.escapeShellArg defaultModel}; then
          echo 'the pstack model sheet on ${hostName} does not match the OpenCode Go snapshot' >&2
          failed=1
        fi
      ''}

      ${lib.optionalString (plugin == null) ''
        echo 'missing home.activation.opencodePlugin on ${hostName}' >&2
        failed=1
      ''}
      ${lib.optionalString (plugin != null) ''
        if [ ${esc (lib.boolToString (lib.elem "opencodeSettings" (afterOf plugin)))} != true ]; then
          echo 'opencodePlugin must run after opencodeSettings on ${hostName}' >&2
          failed=1
        fi
        ${runBlock "plugin" plugin home [
          [
            "plugin"
            "add"
            pstackSpec
          ]
        ] hostName}
      ''}

      ${lib.optionalString (authExpected && auth == null) ''
        echo 'missing home.activation.opencodeAuth on production output ${hostName}' >&2
        failed=1
      ''}
      ${lib.optionalString (!authExpected && auth != null) ''
        echo 'unexpected Home Manager credential import on ${hostName}' >&2
        failed=1
      ''}
      ${lib.optionalString (authExpected && auth != null) ''
        ${runBlock "auth" auth home [
          [
            "--opencode"
            "${opencode}/bin/opencode"
            "--credential"
            "opencode-go=${keyDirectory}/opencode_go_api_key"
          ]
        ] hostName}
        if [ ${esc (lib.boolToString (lib.elem "nixConfigSecretsPublish" (afterOf auth)))} != true ]; then
          echo 'opencodeAuth must run after nixConfigSecretsPublish on ${hostName}' >&2
          failed=1
        fi
      ''}
    '';

in
pkgs.runCommand "opencode-tests"
  {
    nativeBuildInputs = [
      pkgs.diffutils
      pkgs.python3
    ];
  }
  ''
    ${lib.optionalString (entries == null) configurations.guard}
    failed=0

    ${lib.concatMapStringsSep "\n" assertHost (
      if entries == null then configurations.userEntries else entries
    )}

    if [ "$failed" != "0" ]; then
      exit 1
    fi

    touch $out
  ''
