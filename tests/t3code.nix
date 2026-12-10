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

  The values themselves are not copied here. `settings.nix` is the one place
  they live, and copying them would compare a literal against itself. What the
  host-specific values depend on is checked where it can be: tests/host-options.nix
  compares every option `modules/shared/host.nix` declares between the system
  and the Home Manager user, so a `my.t3code` value that fails to reach the user
  side fails there.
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

  documentsOf = t3code: import ../home/h82/t3code/settings.nix { inherit t3code; };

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
    storageCleanup = {
      worktreeKeepWhen = "divergent";
      worktreeSettledAfterDays = 1;
      worktreeOnMerge = false;
      worktreeOnDelete = false;
      worktreeUnchanged = false;
      # Declared nowhere, so the merge must leave it.
      browserArtifactsAfterDays = 3;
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
            "browserArtifactsAfterDays"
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

  assertUser =
    entry:
    let
      hostName = entry.name;
      userConfig = entry.user;
      documents = documentsOf userConfig.my.t3code;

      # Home Manager resolves each entry's destination from `target`, which
      # only defaults to the attribute name, so the lookup compares resolved
      # targets rather than attribute names.
      targets = map (file: file.target or "") (lib.attrValues (userConfig.home.file or { }));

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
    in
    ''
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

  ${lib.concatMapStringsSep "\n" assertUser userEntries}

  if [ "$failed" != "0" ]; then
    exit 1
  fi

  touch $out
''
