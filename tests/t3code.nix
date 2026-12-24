/*
  Check interface:

    import ./tests/t3code.nix { inherit pkgs self; }

  Asserts that T3 Code's declared settings reach user `h82` through the right
  tier on every Home Manager user environment `tests/lib/configurations.nix`
  yields, NixOS and macOS, production and bootstrap alike. T3 Code rewrites the
  three files itself, so a store symlink cannot live at any of them and
  activation merges the declared keys into each instead.

  Verifies, per configuration:
  - `home.activation.t3codeSettings`, `.t3codeClientSettings`, and
    `.t3codeDesktopSettings` exist, run after installPackages, and name the
    packaged merger. None may swallow the merger's exit status, which would
    turn a refusal into a silent no-op.
  - each block hands the merger the declared document this check re-renders
    from `home/h82/t3code/settings.nix` with the user's own `my.t3code` values,
    so a block that renders a different document than the file it claims to
    apply fails here rather than at a switch.
  - the ledger belongs to the environment settings alone: `providerInstances`
    and `providerModelPreferences` are the only keyed maps, and a merge of a
    document without them must not carry `--ledger`.
  - no Home Manager file targets any of the three, since an activation-time
    merge and a store symlink are mutually exclusive.
  - executed in a scratch HOME over a divergent seed, each merge applies every
    declared value, keeps a key the declaration does not own, keeps the
    environment id read-aloud carries, keeps a provider entry the user added,
    and leaves nothing for a second run to change. A merger refusal fails the
    activation.
  - an absent file is created 0600, which the merger owns.
  - every speech model the declarations need has a Home Manager link at the
    flat name the application stores it under, pointing into the store, and one
    store path per link. The expected set is derived here rather than read from
    the module, so dropping the voice-activity or alignment model that "no
    download button" also needs fails here.
  - `home.activation.t3codeSpeechRuntime` runs after installPackages, writes
    nothing on a dry run, and on a real run replaces a directory the
    application extracted itself with a link to the store copy, then does the
    same again over its own link. Home Manager cannot do this, because it
    refuses to replace a real directory with a link.

  The values themselves are not copied here. `settings.nix` is the one place
  they live, and copying them would compare a literal against itself. What the
  host-specific values depend on is checked where it can be: tests/host-options.nix
  compares every option `modules/shared/host.nix` declares between the system
  and the Home Manager user, so a `my.t3code` value that fails to reach the user
  side fails there. The catalog's digests are checked where they can be too:
  `nix run .#t3code-speech-catalog` regenerates
  `packages/t3code-speech-release.json` from the pinned release, and a model
  whose digest moved fails its own fetch at build time.
*/
{
  pkgs,
  self,
  entries ? null,
}:
let
  inherit (pkgs) lib;

  configurations = import ./lib/configurations.nix { inherit pkgs self; };

  esc = value: lib.escapeShellArg (toString value);

  executeActivation = import ./lib/agent-activation.nix { inherit pkgs; };

  documentsOf =
    my:
    import ../home/h82/t3code/settings.nix {
      inherit lib;
      inherit (my) t3code hostName;
    };

  stateDir = ".t3/userdata";
  settingsFile = "${stateDir}/settings.json";
  clientSettingsFile = "${stateDir}/client-settings.json";
  desktopSettingsFile = "${stateDir}/desktop-settings.json";

  # Every declared scalar of the environment settings, seeded at a value the
  # merge has to replace, beside a leaf, a provider entry, and a top-level key
  # the declaration does not name. Those three must survive.
  serverSeed = {
    activationUnmanaged = "keep";
    defaultAutoPull = false;
    enableAgentDeviceAccess = false;
    enableDeviceSupport = false;
    simlockDeviceHostsEnabled = false;
    simlockDeviceHosts = [
      {
        id = "simlock-local";
        gatewayUrl = "http://127.0.0.1:9999";
      }
      { id = "unmanaged-pool"; }
    ];
    githubStarPromptDismissed = false;
    idleCompaction = "divergent";
    snoozeLimitedThreads = false;
    autoResumeLimitedThreads = false;
    linkedEnvironmentsEnabled = false;
    sidebarAutoSettleKeepPullRequests = false;
    defaultThreadEnvMode = "divergent";
    addProjectBaseDirectory = "divergent";
    ghqCloneLayout = false;
    branchNamingMode = "divergent";
    reviewGuidesEnabled = false;
    speechModelId = "divergent";
    speechAcceleration = "divergent";
    defaultModelSelection = {
      instanceId = "claudeAgent";
      model = "claude-opus-5-5";
      options = [
        {
          id = "effort";
          value = "xhigh";
        }
      ];
    };
    fallbackModelSelection = {
      instanceId = "pi";
      model = "divergent";
    };
    textGenerationModelSelection = {
      instanceId = "pi";
      model = "divergent";
    };
    storageCleanup = {
      browserArtifactsAfterDays = 3;
      logsAfterDays = 3;
      worktreeKeepWhen = "divergent";
      worktreeSettledAfterDays = 1;
      worktreeOnMerge = false;
      worktreeOnDelete = false;
      worktreeUnchanged = false;
      # Declared nowhere, so the merge must leave it.
      activationUnmanaged = "keep";
    };
    agentFeedback.mode = "divergent";
    sourceControlWritingStyle = {
      mode = "divergent";
      # Declared nowhere, so the merge must leave it.
      followChangeRequestTemplates = false;
    };
    providerInstances = {
      cursor.driver = "cursor";
      pi = {
        driver = "pi";
        enabled = false;
        usageAccess = "denied";
      };
      codex = {
        driver = "codex";
        enabled = false;
        usageAccess = "denied";
        config = {
          homePath = "/divergent";
          setupMode = "managed";
        };
        environment = [
          {
            name = "CODEX_HOME";
            value = "/divergent";
            sensitive = false;
          }
        ];
      };
    };
    providerModelPreferences = {
      cursor.hiddenModels = [ ];
      pi.modelOrder = [ "divergent" ];
    };
  };

  # A handful of divergent markers, the collected device list, and the
  # environment id read-aloud carries. The device list and the environment id
  # are this install's, so the merge must leave both while it replaces the
  # preference beside them.
  clientSeed = {
    activationUnmanaged = "keep";
    notificationMode = "divergent";
    fontSizeInterface = 1;
    fontFamilySans = "divergent";
    voiceMicrophone = "divergent";
    voiceMicrophones = [
      {
        kind = "default";
      }
    ];
    readAloud = {
      environmentId = "00000000-0000-0000-0000-000000000000";
      provider = "divergent";
      voice = "divergent";
      backgroundPlayback = false;
    };
  };

  merges =
    documents:
    let
      expected = name: document: pkgs.writeText name (builtins.toJSON document);
    in
    [
      {
        attr = "t3codeSettings";
        file = settingsFile;
        document = documents.server;
        declaredPath = expected "t3code-expected-settings.json" documents.server;
        inherit serverSeed;
        preservePaths = [
          [ "activationUnmanaged" ]
          [
            "storageCleanup"
            "activationUnmanaged"
          ]
          [
            "sourceControlWritingStyle"
            "followChangeRequestTemplates"
          ]
          [
            "providerInstances"
            "cursor"
          ]
          [
            "providerModelPreferences"
            "cursor"
          ]
        ];
        ledger = true;
      }
      {
        attr = "t3codeClientSettings";
        file = clientSettingsFile;
        document = documents.client;
        declaredPath = expected "t3code-expected-client-settings.json" documents.client;
        inherit clientSeed;
        preservePaths = [
          [ "activationUnmanaged" ]
          [
            "readAloud"
            "environmentId"
          ]
          [ "voiceMicrophones" ]
        ];
        ledger = false;
      }
      {
        attr = "t3codeDesktopSettings";
        file = desktopSettingsFile;
        document = documents.desktop;
        declaredPath = expected "t3code-expected-desktop-settings.json" documents.desktop;
        ledger = false;
      }
    ];

  # The models a host must find installed, derived here rather than read from
  # the module: the two the pipeline loads beside the chosen ones are this
  # check's claim about what "no download button" takes, not a detail the
  # module may drop silently.
  neededModels =
    t3code:
    lib.unique (
      [
        t3code.speech.modelId
        t3code.readAloud.model
        "handy-computer/silero-vad-v6.2-gguf"
        "yashsingh1/mms-forced-aligner-gguf"
      ]
      ++ t3code.speech.models
    );

  assertUser =
    entry:
    let
      hostName = entry.name;
      userConfig = entry.user;
      home = userConfig.home.homeDirectory or "";
      documents = documentsOf userConfig.my;
      models = import ../packages/t3code-speech.nix { inherit pkgs; };
      speechDirectory = ".t3/userdata/speech";
      expectedModelLinks = lib.sort builtins.lessThan (
        map (id: "${speechDirectory}/models/${models.modelFileName id}") (neededModels userConfig.my.t3code)
      );
      actualModelLinks = lib.sort builtins.lessThan (
        lib.filter (name: lib.hasPrefix "${speechDirectory}/models/" name) (
          lib.attrNames (userConfig.home.file or { })
        )
      );
      linkedSources = map (name: toString (userConfig.home.file.${name}.source or "")) actualModelLinks;
      runtimeActivation = userConfig.home.activation.t3codeSpeechRuntime or null;
      runtimeScript = if runtimeActivation == null then "" else (runtimeActivation.data or "");

      # Home Manager resolves each entry's destination from `target`, which
      # only defaults to the attribute name, so the lookup compares resolved
      # targets rather than attribute names.
      targets = map (file: file.target or "") (lib.attrValues (userConfig.home.file or { }));

      # A Codex instance shares ~/.codex only when its config declares that home
      # and a non-managed setup mode. The owned provider entry replaces the whole
      # instance, so a managed home or CODEX_HOME set in the app is replaced.
      providerRow = lib.findFirst (row: row.path == [ "providerInstances" ]) null (
        documents.server.ownEntries or [ ]
      );
      codexEntry = if providerRow == null then { } else providerRow.entries.codex or { };
      codexChecks =
        lib.optionalString
          (
            !(
              (codexEntry.driver or null) == "codex"
              && (codexEntry.enabled or false) == true
              && (codexEntry.usageAccess or null) == "allowed"
              && (codexEntry.config.homePath or null) == "~/.codex"
              && (codexEntry.config.setupMode or null) != "managed"
              && (codexEntry.config.setupMode or null) != null
            )
          )
          ''
            echo 'the Codex instance on ${hostName} must be enabled, allow usage access, and declare config.homePath "~/.codex" with a non-managed config.setupMode' >&2
            failed=1
          '';

      mergeChecks =
        merge:
        let
          activation = userConfig.home.activation.${merge.attr} or null;
          script = if activation == null then "" else (activation.data or "");
          # After installPackages, so a refusal cannot strand linkGeneration
          # and installPackages behind it.
          runsAfterPackages = lib.elem "installPackages" (
            if activation == null then [ ] else (activation.after or [ ])
          );
        in
        ''
          ${lib.optionalString (activation == null) ''
            echo 'missing home.activation.${merge.attr} on ${hostName}' >&2
            failed=1
          ''}
          ${lib.optionalString (activation != null) ''
            if [ ${esc (lib.boolToString runsAfterPackages)} != "true" ]; then
              echo 'home.activation.${merge.attr} must run after installPackages on ${hostName}' >&2
              failed=1
            fi

            if ! grep -qF '/bin/agent-settings' <<<${esc script}; then
              echo 'the ${merge.attr} activation script must invoke the packaged merger on ${hostName}' >&2
              failed=1
            fi

            ${
              if merge.ledger then
                ''
                  if ! grep -qF -- '--ledger' <<<${esc script}; then
                    echo 'the ${merge.attr} activation script must pass an ownership ledger on ${hostName}' >&2
                    failed=1
                  fi
                ''
              else
                ''
                  if grep -qF -- '--ledger' <<<${esc script}; then
                    echo 'the ${merge.attr} document owns no keyed map, so it needs no ledger on ${hostName}' >&2
                    failed=1
                  fi
                ''
            }

            # Swallowing the merger's exit status turns a refusal into a silent
            # no-op. `|| true` is only the most obvious spelling, so this
            # matches the equivalents too; comments are stripped first, because
            # the block documents why the swallow is absent.
            if printf '%s' ${esc script} | grep -v '^[[:space:]]*#' \
              | grep -E '(\|\|[[:space:]]*(true|:|echo)|;[[:space:]]*true|set \+e)' >/dev/null; then
              echo 'the ${merge.attr} activation script must not swallow the merger exit status on ${hostName}' >&2
              failed=1
            fi

            # Read the document the merger is actually handed rather than
            # trusting that the block renders the one it names.
            declaredArg=$(printf '%s' ${esc script} \
              | tr '\n' ' ' | grep -oE -- '--declared[[:space:]]+/nix/store/[^[:space:]]+' \
              | sed -n '1p' | awk '{print $2}' || true)
            if [ -z "$declaredArg" ]; then
              echo 'the ${merge.attr} activation script passes no declared-settings file on ${hostName}' >&2
              failed=1
            elif ! diff -u "$declaredArg" ${merge.declaredPath} >/dev/null; then
              echo 'the document ${merge.attr} renders drifted from home/h82/t3code/settings.nix on ${hostName}' >&2
              failed=1
            fi

            ${executeActivation {
              inherit script;
              home = userConfig.home.homeDirectory or "";
              contract = {
                file = merge.file;
                declared = merge.document;
              }
              // lib.optionalAttrs (merge ? preservePaths) { inherit (merge) preservePaths; }
              // lib.optionalAttrs (merge ? serverSeed) { seed = merge.serverSeed; }
              // lib.optionalAttrs (merge ? clientSeed) { seed = merge.clientSeed; };
            }}
          ''}
        '';

      speechChecks = ''
        expected_links='${lib.concatStringsSep " " expectedModelLinks}'
        actual_links='${lib.concatStringsSep " " actualModelLinks}'
        if [ "$expected_links" != "$actual_links" ]; then
          echo 'the speech model links on ${hostName} are not the ones the declarations need, expected "'"$expected_links"'" and found "'"$actual_links"'"' >&2
          failed=1
        fi
        if [ ${
          esc (lib.boolToString (lib.all (source: lib.hasPrefix "/nix/store/" source) linkedSources))
        } != "true" ]; then
          echo 'a speech model link on ${hostName} does not point into the store' >&2
          failed=1
        fi
        if [ ${
          esc (lib.boolToString (lib.length (lib.unique linkedSources) == lib.length linkedSources))
        } != "true" ]; then
          echo 'two speech model links on ${hostName} share one store path' >&2
          failed=1
        fi
      '';

      # The runtime is a directory the application extracts itself, so the
      # switch replaces it rather than linking through Home Manager. That means
      # the block itself carries the behaviour worth pinning: a dry run writes
      # nothing, and a real run replaces a directory the application already
      # extracted with a link to the store copy.
      runtimeChecks = ''
        ${lib.optionalString (runtimeActivation == null) ''
          echo 'missing home.activation.t3codeSpeechRuntime on ${hostName}' >&2
          failed=1
        ''}
        ${lib.optionalString (runtimeActivation != null) ''
          if [ ${
            esc (lib.boolToString (lib.elem "installPackages" (runtimeActivation.after or [ ])))
          } != "true" ]; then
            echo 'home.activation.t3codeSpeechRuntime must run after installPackages on ${hostName}' >&2
            failed=1
          fi
          speech_dry=$(mktemp -d)
          speech_run=$(mktemp -d)
          printf '%s' ${esc runtimeScript} | sed "s|${home}|$speech_dry|g" >speech-dry.sh
          printf '%s' ${esc runtimeScript} | sed "s|${home}|$speech_run|g" >speech-run.sh
          DRY_RUN=1 bash speech-dry.sh
          if [ -e "$speech_dry/.t3" ]; then
            echo 'the T3 Code speech runtime activation must write nothing on a dry run on ${hostName}' >&2
            failed=1
          fi
          link=$(grep -oE 'ln -sfn [^ ]+ [^ ]+' speech-run.sh | sed -n '1p')
          if [ -z "$link" ]; then
            echo 'the T3 Code speech runtime activation on ${hostName} places no link' >&2
            failed=1
          else
            runtime_source=$(awk '{print $3}' <<<"$link")
            runtime_target=$(awk '{print $4}' <<<"$link")
            if [[ $runtime_target != "$speech_run/${speechDirectory}/runtime/audio-cpp-"* ]]; then
              echo 'the T3 Code speech runtime activation on ${hostName} targets "'"$runtime_target"'"' >&2
              failed=1
            fi
            mkdir -p "$runtime_target"
            touch "$runtime_target/libaudiocpp"
            bash speech-run.sh
            if [ ! -L "$runtime_target" ]; then
              echo 'the T3 Code speech runtime activation did not replace the extracted directory with a link on ${hostName}' >&2
              failed=1
            elif [ "$(readlink "$runtime_target")" != "$runtime_source" ]; then
              echo 'the T3 Code speech runtime link on ${hostName} points at "'"$(readlink "$runtime_target")"'"' >&2
              failed=1
            fi
            bash speech-run.sh
            if [ "$(readlink "$runtime_target")" != "$runtime_source" ]; then
              echo 'the T3 Code speech runtime activation is not idempotent on ${hostName}' >&2
              failed=1
            fi
          fi
          rm -rf "$speech_dry" "$speech_run" speech-dry.sh speech-run.sh
        ''}
      '';
    in
    ''
      ${speechChecks}
      ${runtimeChecks}
      ${codexChecks}
      ${lib.concatMapStringsSep "\n" mergeChecks (merges documents)}
      ${lib.concatMapStringsSep "\n" (
        merge:
        lib.optionalString (lib.elem merge.file targets) ''
          echo 'Home Manager must not target ~/${merge.file} on ${hostName}; T3 Code rewrites it' >&2
          failed=1
        ''
      ) (merges documents)}
    '';

  userEntries = if entries == null then configurations.userEntries else entries;
in
pkgs.runCommand "t3code-tests" { nativeBuildInputs = [ pkgs.diffutils ]; } ''
  ${lib.optionalString (entries == null) configurations.guard}
  failed=0

  ${
    let
      settings = documentsOf {
        hostName = "Test.Host_42";
        t3code = { };
      };
      pools = settings.server.own.simlockDeviceHosts;
    in
    lib.optionalString
      (
        !(
          lib.length pools == 1
          && (builtins.head pools).id == "simlock-test-host-42"
          && (builtins.head pools).label == "Simlock (Test.Host_42)"
          && (builtins.head pools).maxLeases == 20
          && (builtins.head pools).maxLeaseMinutes == 60
          && (builtins.head pools).agentToken == "••••••"
        )
      )
      ''
        echo "Simlock needs one host-specific ID, the original host label, a redacted token, and a limit of 20 concurrent 60-minute leases" >&2
        failed=1
      ''
  }

  ${lib.concatMapStringsSep "\n" assertUser userEntries}

  if [ "$failed" != "0" ]; then
    exit 1
  fi

  touch $out
''
