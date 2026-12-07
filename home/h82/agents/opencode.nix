{
  config,
  pkgs,
  lib,
  ...
}:
let
  opencode = import ../../../packages/opencode.nix { inherit pkgs; };
  tools = import ../../../packages/agent-tools.nix { inherit pkgs; };
  merger = "${tools.agentSettings}/bin/agent-settings";
  authSync = "${tools.opencodeAuthSync}/bin/opencode-auth-sync";
  settingsFile = "${config.home.homeDirectory}/.config/opencode/opencode.json";

  keyDirectory = config.my.secrets.stateDir;

  # OpenCode's own catalog already routes each Go model over the protocol it
  # is served on, so the snapshot only sets the limits and prices.
  goCatalog = (builtins.fromJSON (builtins.readFile ./opencode-go-catalog.json)).data;
  goModels = lib.listToAttrs (
    map (
      row:
      lib.nameValuePair row.id (
        {
          inherit (row) name;
          limit = {
            inherit (row.limit) context output;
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
        }
      )
    ) goCatalog
  );

  fff = import ./fff-server.nix { inherit pkgs; };
  decide = import ./decide-server.nix { inherit config pkgs; };
  deft = import ./deft-server.nix;
  exa = import ./exa-server.nix { inherit config; };
  context7 = import ./context7-server.nix { inherit config; };
  firecrawl = import ./firecrawl-server.nix { inherit config pkgs; };

  # The pstack plugin reads this sheet for the session-hook setting, and the
  # instructions array below loads its role lines into every session. OpenCode
  # never rewrites the sheet, so it can be a store symlink.
  pstackModels = import ./opencode/pstack-models.nix;
  pstackSheet = pkgs.writeText "pstack-models.md" pstackModels.text;
  pstackSheetPath = "${config.home.homeDirectory}/${pstackModels.path}";

  # The root session does the main work, so it runs the strongest all-round
  # model in the Artificial Analysis data rather than the cheapest one. The
  # root model setting does not keep a #variant, and minimax-m4's own default
  # effort is max, so the plain ID runs at the measured level.
  defaultModel = "opencode-go/minimax-m4";

  # The release each plugin's flake input is pinned to, in the name@spec form
  # OpenCode already accepts, so the entry an earlier unpinned install left in
  # the file is replaced rather than joined by a second one. pstack's package
  # root exports its OpenCode 2 server plugin.
  pins = import ./agent-plugin-pins.nix;
  plugins = map (
    name:
    let
      pin = pins.${name};
      repository = "${name}@git+https://github.com/${pin.upstream}";
    in
    {
      inherit repository;
      spec = "${repository}.git#${pin.expectedRev}";
    }
  ) [ "pstack" ];

  declared = pkgs.writeText "opencode-declared-settings.json" (
    builtins.toJSON {
      set.update = "disable";
      set.shell = "${pkgs.bash}/bin/bash";
      set.model = defaultModel;
      # OpenCode Go is the only provider. The last matching rule wins, so the
      # allow after the catch-all deny keeps Go and hides every other provider,
      # including those whose credentials earlier generations imported.
      own.policies = [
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
      prefixEntries =
        map (plugin: {
          path = [ "plugins" ];
          prefix = plugin.repository;
          value = plugin.spec;
        }) plugins
        # The instructions array is a plain string list, so a prefix entry
        # replaces this sheet's path without dropping entries the owner added.
        ++ [
          {
            path = [ "instructions" ];
            prefix = pstackSheetPath;
            value = pstackSheetPath;
          }
        ]
        # A null value only drops the entry an earlier generation added for
        # the retired Compound Engineering plugin.
        ++ [
          {
            path = [ "plugins" ];
            prefix = "compound-engineering@";
            value = null;
          }
        ];
      ownEntries = [
        # The empty sets remove the Synthetic and Anthropic rows earlier
        # generations declared, including the disabled rows that hid catalog
        # models; delete them once every host has applied them.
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
          entries = goModels;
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
          entries = {
            fff = {
              type = "local";
              command = [ fff.command ] ++ fff.args;
            };
            decide = {
              type = "local";
              command = [ decide.command ];
            };
            firecrawl = {
              type = "local";
              command = [ firecrawl.command ] ++ firecrawl.args;
              environment = firecrawl.env;
            };
            deft = {
              type = "remote";
              inherit (deft) url;
              # Deft needs no login, so OpenCode is told not to probe for OAuth.
              oauth = false;
            };
            # OpenCode substitutes {file:} when it reads its configuration, so
            # the key stays in the key file. A missing file leaves a bare
            # `Bearer`, which both services read as anonymous.
            exa = {
              type = "remote";
              inherit (exa) url;
              oauth = false;
              headers.Authorization = "Bearer {file:${exa.keyFile}}";
            };
            context7 = {
              type = "remote";
              inherit (context7) url;
              oauth = false;
              headers.Authorization = "Bearer {file:${context7.keyFile}}";
            };
          };
        }
      ];
    }
  );
in
{
  home.packages = [
    opencode
    tools.opencodeServingModel
  ];

  # The pstack sheet is read, never written, by OpenCode or the plugin, so a
  # store symlink is safe here unlike opencode.json.
  home.file.${pstackModels.path}.source = pstackSheet;

  # OpenCode rewrites its own config (`plugin add` and the settings it saves),
  # so activation assigns the declared keys and leaves the rest as it wrote
  # it. The update check is off because the release pin owns the version.
  home.activation.opencodeSettings = lib.hm.dag.entryAfter [ "installPackages" ] ''
    if [[ ! -v DRY_RUN ]]; then
      ${merger} --label OpenCode \
        --settings ${lib.escapeShellArg settingsFile} \
        --declared ${declared} \
        --ledger ${lib.escapeShellArg "${config.home.homeDirectory}/.config/opencode/opencode-ownership.json"}
    fi
  '';

  # Installs the pinned plugins into OpenCode's cache now, instead of leaving
  # the first session to fetch them in the background. Each fetches from
  # GitHub, so a failure warns and the switch goes on; OpenCode installs the
  # plugin itself on first use.
  home.activation.opencodePlugin = lib.hm.dag.entryAfter [ "opencodeSettings" ] ''
    if [[ ! -v DRY_RUN ]]; then
    ${lib.concatMapStrings (plugin: ''
      if ! ${opencode}/bin/opencode plugin add ${lib.escapeShellArg plugin.spec}; then
        echo 'opencodePlugin: could not pre-install ${plugin.repository}; OpenCode installs it on first use.' >&2
      fi
    '') plugins}
    fi
  '';

  # NixOS imports after SOPS publication, without waiting for Home Manager.
  home.activation.opencodeAuth = lib.mkIf (config.my.kind == "darwin" && !config.my.bootstrap) (
    lib.hm.dag.entryAfter [ "nixConfigSecretsPublish" ] ''
      if [[ ! -v DRY_RUN ]]; then
        ${authSync} --opencode ${opencode}/bin/opencode \
          --credential opencode-go=${lib.escapeShellArg "${keyDirectory}/opencode_go_api_key"}
      fi
    ''
  );
}
