/*
  T3 Code's declared settings, in the shape the `agent-settings` merger
  (`scripts/agent-settings`) applies: `set` assigns scalars, `setPaths`
  assigns leaves inside an object, `own` replaces a whole value, and
  `ownEntries` upserts named entries of a map and prunes the ones an earlier
  apply wrote that the declaration no longer names.

  The declaration is written to match the application's own state, not this
  repository's shape: T3 Code keeps everything under `$T3CODE_HOME/userdata`,
  which is `~/.t3/userdata` on both hosts, and splits it across three files.

  - `settings.json` belongs to the environment, so the server the desktop app
    embeds and a `t3 serve` on the same host read one document. The upstream
    error message for a linked environment names this file, which is how the
    application documents it.
  - `client-settings.json` belongs to the desktop application on this host.
    Its reader (`DesktopClientSettings`) names it as the desktop's own.
  - `desktop-settings.json` holds the window geometry and the access posture
    of this host's server.

  `keybindings.json` is deliberately not declared: the file this machine holds
  is the application's own `DEFAULT_KEYBINDINGS` list, all 95 entries, with no
  customization. Declaring it would pin today's defaults and drop every
  shortcut and default a later release adds.

  Values the application derives are left out for the same reason a default is
  left alone: nothing here can compute a microphone device id, an environment
  id, or a timestamp. That covers `voiceMicrophones` (the discovered device
  list), `readAloud.environmentId` (this install's environment, which differs
  on every machine), `onboardingCompletedAt`, `mainWindowBounds` and
  `mainWindowMaximized` (window state the app saves as it moves), and
  `providerDisplayNamesMigrated`, `deviceOnboardingCompleted`, and
  `projectSettingsFolded` (records that a one-time migration or flow ran).
  Collections the application appends to as the user works stay out too,
  `speechCustomWords`, `favorites`, `browserProfiles`, `sidebarRowLayout`,
  `sidebarProjectGroupingOverrides`, `pullRequestMergeMethodOverrides`,
  `projectSettingsOverrides`, `projectScriptOverrides`, and
  `loadBalancingWeights` among them, because they are empty on a fresh install
  and a declaration would only reset them.

  The speech model and what runs it, the microphone, and the server's access
  posture come from `my.t3code`, so one host can differ from another without
  a second copy of this document.
*/
{
  t3code,
  hostName,
  lib,
}:
let
  slug = lib.concatStringsSep "-" (
    lib.filter (part: builtins.isString part && part != "") (
      builtins.split "[^a-z0-9]+" (lib.toLower hostName)
    )
  );
in
{
  server = {
    set = {
      defaultAutoPull = true;
      enableAgentDeviceAccess = true;
      enableDeviceSupport = true;
      # Without this the server ignores every Simlock host added in Settings.
      simlockDeviceHostsEnabled = true;
      githubStarPromptDismissed = true;
      idleCompaction = "beforeCacheExpires";
      snoozeLimitedThreads = true;
      autoResumeLimitedThreads = true;
      sidebarAutoSettleKeepPullRequests = true;
      defaultThreadEnvMode = "worktree";
      addProjectBaseDirectory = "~/src";
      ghqCloneLayout = true;
      branchNamingMode = "semantic";
      reviewGuidesEnabled = true;
      threadGroupsEnabled = true;
      backgroundCompactionEnabled = true;
      speechModelId = t3code.speech.modelId;
      speechAcceleration = t3code.speech.acceleration;
    };

    # Leaves rather than whole objects, so a key a later release adds to
    # `storageCleanup` or beside `mode` keeps its own default instead of being
    # dropped by a replacement.
    setPaths = [
      {
        path = [
          "storageCleanup"
          "browserArtifactsAfterDays"
        ];
        value = 8;
      }
      {
        path = [
          "storageCleanup"
          "logsAfterDays"
        ];
        value = 8;
      }
      {
        path = [
          "storageCleanup"
          "worktreeKeepWhen"
        ];
        value = "tracked-changes";
      }
      {
        path = [
          "storageCleanup"
          "worktreeSettledAfterDays"
        ];
        value = 8;
      }
      {
        path = [
          "storageCleanup"
          "worktreeOnMerge"
        ];
        value = true;
      }
      {
        path = [
          "storageCleanup"
          "worktreeOnDelete"
        ];
        value = true;
      }
      {
        path = [
          "storageCleanup"
          "worktreeUnchanged"
        ];
        value = true;
      }
      {
        path = [
          "agentFeedback"
          "mode"
        ];
        value = "on-request";
      }
      {
        path = [
          "sourceControlWritingStyle"
          "mode"
        ];
        value = "conventional_commits";
      }
    ];

    # A model selection is one choice, so the whole object is the unit: a
    # leftover `options` entry from an earlier pick must not survive a change
    # of model.
    own = {
      # T3 resolves this redaction marker against its per-host secret store.
      # Keep the ID stable so a switch retains the existing agent token.
      simlockDeviceHosts = [
        {
          kind = "simlock";
          id = "simlock-${slug}";
          label = "Simlock (${hostName})";
          gatewayUrl = "http://127.0.0.1:4701";
          agentToken = "••••••";
          maxLeases = 20;
          maxLeaseMinutes = 60;
        }
      ];

      defaultModelSelection = {
        instanceId = "claudeAgent";
        model = "claude-opus-5-6";
        options = [
          {
            id = "effort";
            value = "medium";
          }
        ];
      };
      speechPostProcessingModelSelection = {
        instanceId = "pi";
        model = "synthetic/hf:thinkingmachines/Inkling-2-Mini";
      };
      fallbackModelSelection = {
        instanceId = "codex";
        model = "gpt-6.3-astra";
        options = [
          {
            id = "reasoningEffort";
            value = "low";
          }
          {
            id = "serviceTier";
            value = "default";
          }
        ];
      };
      textGenerationModelSelection = {
        instanceId = "codex";
        model = "gpt-6-luna";
        options = [
          {
            id = "reasoningEffort";
            value = "medium";
          }
          {
            id = "serviceTier";
            value = "default";
          }
        ];
      };
      reviewGuideModelSelection = {
        instanceId = "pi";
        model = "synthetic/hf:deepseek-ai/DeepSeek-V4.1-Flash-1214";
        options = [
          {
            id = "thinking";
            value = "high";
          }
        ];
      };
    };

    # Both maps are keyed by provider, and the application adds to them when a
    # provider is configured or a model is hidden, so the merge owns one entry
    # at a time and the ledger prunes only what an earlier apply wrote.
    ownEntries = [
      {
        path = [ "providerInstances" ];
        entries = {
          pi = {
            driver = "pi";
            enabled = true;
            usageAccess = "allowed";
          };
          # T3 Code gives a Codex instance its own home when its config names
          # homePath, shadowHomePath, or setupMode "managed". Declare homePath
          # ~/.codex and setupMode "existing" so sessions share ~/.codex, where
          # the declared settings, instructions, and skills live. The whole
          # entry is owned, so a managed home left in the app is replaced.
          codex = {
            driver = "codex";
            enabled = true;
            usageAccess = "allowed";
            config = {
              homePath = "~/.codex";
              setupMode = "existing";
            };
          };
          claudeAgent = {
            driver = "claudeAgent";
            usageAccess = "allowed";
          };
        };
      }
      {
        path = [ "providerModelPreferences" ];
        entries.pi = {
          hiddenModels = [ "default" ];
          modelOrder = [ ];
        };
      }
    ];
  };

  client = {
    set = {
      notificationMode = "notifications-and-sound";
      inAppNotificationsEnabled = true;
      diffColorScheme = "red-green";
      chatWidth = "comfortable";
      htmlPreviewWidth = "chat";
      effortDisplay = "label";
      loadBalancingEnabled = false;
      appearanceContrast = 100;
      panelAnimationDurationMs = 0;
      browserDefaultZoomFactor = 1;
      browserDefaultAppearance = "system";
      browserRecordingFrameRate = 60;
      browserRecordingShowKeyPresses = false;
      browserRecordingShowMousePresses = false;
      browserLinkTarget = "system";
      browserSearchEngine = "google";
      browserCustomSearchUrl = "";
      browserAutoShowFloatingPreview = true;
      browserDefaultProfileId = "default";
      confirmQuit = "hold";
      confirmThreadArchive = false;
      confirmTerminalClose = true;
      confirmThreadDelete = true;
      confirmThreadUnpin = false;
      diffFilesCollapsed = true;
      diffIgnoreWhitespace = true;
      diffLayout = "stacked";
      environmentIdentificationMode = "artwork";
      glassOpacity = 80;
      fontSizeInterface = 16;
      fontSizePrompt = 14;
      fontSizeCode = 13;
      fontSizeTerminal = 12;
      # Both families are in modules/shared/font-packages.nix, so the same two
      # names resolve on either host.
      fontFamilySans = "Pretendard";
      fontFamilyCode = "Jetendard";
      fontFamilyComposer = "";
      fontFamilyTerminal = "";
      fontSmoothing = true;
      githubStarPromptDismissed = true;
      persistComposerContextStrip = true;
      pullRequestLinksOpenInApp = true;
      composerRichTextEnabled = true;
      sendShortcut = "enter";
      followUpBehavior = "steer";
      sideThreadOpenTarget = "panel";
      proactivePanelsEnabled = false;
      showSkillsInSlashMenu = true;
      boringSidebarEnabled = false;
      boringSidebarMultilineRows = false;
      threadPopoutWindowsEnabled = true;
      toolCallVisibility = "showAll";
      screenReaderAnnouncements = "status";
      screenReaderWindowTitle = false;
      threadDetailsUsageEnabled = false;
      sidebarWorkingShelfEnabled = true;
      sidebarProjectGroupingMode = "repository";
      sidebarProjectSortOrder = "updated_at";
      sidebarThreadSortOrder = "updated_at";
      timestampFormat = "locale";
      voiceMicrophone = t3code.voice.microphone;
      voiceShortcutMode = "auto";
      speechLanguage = "auto";
      speechTranslateToEnglish = false;
      speechSilenceFiltering = true;
      speechStreaming = true;
      speechRemoveFillerWords = true;
      speechCorrectionWord = "";
      language = "ko";
      snapShotEnabled = true;
      snapShotIncludeAccessibility = true;
      snapShotPlaySound = true;
      snapShotSound = "soft-pop";
      snapShotFlash = true;
      snapShotAnimations = true;
      wordWrap = true;
      mathRenderingEnabled = true;
    };

    # Read aloud keeps the environment that serves it: `environmentId` names
    # this install, so it is assigned by the application and only the choice of
    # voice beside it is declared here.
    setPaths = [
      {
        path = [
          "readAloud"
          "provider"
        ];
        value = "local";
      }
      {
        path = [
          "readAloud"
          "model"
        ];
        value = t3code.readAloud.model;
      }
      {
        path = [
          "readAloud"
          "voice"
        ];
        value = "Aiden";
      }
      {
        path = [
          "readAloud"
          "speed"
        ];
        value = 1;
      }
      {
        path = [
          "readAloud"
          "language"
        ];
        value = "auto";
      }
      {
        path = [
          "readAloud"
          "skipCodeBlocks"
        ];
        value = true;
      }
      {
        path = [
          "readAloud"
          "backgroundPlayback"
        ];
        value = true;
      }
      {
        path = [
          "speechPostProcessingPrompt"
          "mode"
        ];
        value = "default";
      }
      {
        path = [
          "speechPostProcessingPrompt"
          "customInstructions"
        ];
        value = "";
      }
      {
        path = [
          "snapShotShortcut"
          "kind"
        ];
        value = "both-shift-keys";
      }
      {
        path = [
          "browserDefaultViewport"
          "_tag"
        ];
        value = "fill";
      }
      # The thread details panel at the top right lists its sections in
      # `threadDetailsItems`. Only the git actions section is declared off, so
      # a section a later release adds keeps its own default.
      {
        path = [
          "threadDetailsItems"
          "gitActions"
        ];
        value = false;
      }
    ];
  };

  desktop.set = {
    serverExposureMode = t3code.desktop.exposure;
    tailscaleServeEnabled = t3code.desktop.tailscaleServe;
  };
}
