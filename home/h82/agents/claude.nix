{
  config,
  pkgs,
  lib,
  inputs,
  ...
}:
let
  pstack = (import ./pstack).claude;
  inherit (pstack) installation;
  streamTimeoutEnabled =
    config.my.kind == "darwin" && config.my.networkRecovery.enable && !config.my.bootstrap;
  merger = "${
    (import ../../../packages/agent-tools.nix { inherit pkgs; }).agentSettings
  }/bin/agent-settings";

  # Declared through the environment because that is where these settings
  # persist.  A variable that only overrides one session -- ANTHROPIC_MODEL,
  # CLAUDE_CODE_EFFORT_LEVEL -- does not move its setting out of the file.
  environmentTier = {
    DISABLE_AUTOUPDATER = "1";
    CLAUDE_CODE_DISABLE_AUTO_MEMORY = "1";
    CLAUDE_CODE_MAX_CONCURRENT_SUBAGENTS = "20";
    CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH = "1";
    # The advisor has no usage restriction, so it drains included usage fast.
    CLAUDE_CODE_DISABLE_ADVISOR_TOOL = "1";
    # Lets a bypass-permissions (full access) session run a command
    # that trips the dangerous-rm check without an approval prompt. Claude
    # Code ignores it whenever any PermissionRequest hook or Bash, Edit, or
    # Read deny or ask rule exists, so one left in ~/.claude/settings.json or
    # an enabled plugin silently brings the prompt back.
    CLAUDE_CODE_EVEN_MORE_DANGEROUSLY_SKIP_PERMISSIONS = "1";
  };

  # Claude Code owns ~/.claude/settings.json and rewrites it whenever a /config
  # option changes, so Home Manager cannot place a read-only store symlink
  # there.  Activation assigns these keys instead and leaves every other key as
  # the agent wrote it.  A key listed here returns to its declared value on the
  # next rebuild; a key absent from here stays the user's permanently.  Note
  # that a project-level .claude/settings.json still outranks this tier.
  settingsTier = {
    language = "korean";
    autoMemoryEnabled = false;
    syncClaudeAiSkills = false;
    syncClaudeAiPlugins = false;
    # `auto` follows the background the terminal reports, so the palette
    # tracks whichever theme Ghostty is running rather than pinning one here.
    theme = "auto";
    preferredNotifChannel = "ghostty";
    agentPushNotifEnabled = false;
    inputNeededNotifEnabled = false;
    # Session transcripts are kept: 0 fails validation, so ten years stands in
    # for "never".  Orphaned worktrees and other swept data share this cutoff.
    cleanupPeriodDays = 3650;
    # Stops claude.ai connectors from loading into local sessions.  A settings
    # key rather than ENABLE_CLAUDEAI_MCP_SERVERS: Claude Code honours it from
    # any settings source, so a project-level file cannot turn it back on, and
    # it does not depend on how the session's environment was built.
    disableClaudeAiConnectors = true;
    # A rebuild resets these two to their declared values, so a /model or
    # /effort choice made in a session lasts until the next switch. The advisor
    # is switched off by CLAUDE_CODE_DISABLE_ADVISOR_TOOL in the env entries
    # below, which GUI and CLI sessions both read from this file. Ultracode
    # stays a per-session opt-in: no `ultracode` key.
    model = "opus[1m]";
    effortLevel = "medium";
  };

  # Leaves assigned inside nested objects of settings.json. A plugin is enabled
  # by one entry of enabledPlugins, an object that also holds the plugins
  # agent-plugins.nix registers, so declaring the whole object in settingsTier
  # would drop theirs. To turn a plugin off, set its value to false rather than
  # deleting the entry: the merge only assigns and never removes a key.
  marketplaceEntries = [
    {
      path = [
        "extraKnownMarketplaces"
        installation.marketplace
      ];
      entries.autoUpdate = false;
      entries.source = {
        source = "directory";
        path = toString inputs.${installation.input};
      };
    }
  ];

  settingsPaths = [
    {
      path = [
        "enabledPlugins"
        installation.id
      ];
      value = true;
    }

    {
      path = [
        "env"
        "DISABLE_AUTOUPDATER"
      ];
      value = "1";
    }
    {
      path = [
        "env"
        "CLAUDE_CODE_SHELL"
      ];
      value = "${pkgs.bash}/bin/bash";
    }
    {
      path = [
        "env"
        "CLAUDE_CODE_DISABLE_ADVISOR_TOOL"
      ];
      value = "1";
    }
    {
      path = [
        "enabledPlugins"
        "cc-plugin-you-should-know@builtin"
      ];
      value = true;
    }
    # Native worktrees start from the remote default branch unless this is
    # `head`, which starts them from the parent's current commit.
    {
      path = [
        "worktree"
        "baseRef"
      ];
      value = "head";
    }
  ];

  # Keys Claude Code reads only from its global config, ~/.claude.json, and
  # never from settings.json.  That file is Claude Code's own runtime state too,
  # so the same merge assigns these keys and leaves the rest untouched.
  globalConfigTier = {
    leftArrowOpensAgents = false;
  };

  renderDeclared =
    name: set: setPaths:
    pkgs.writeText name (
      builtins.toJSON {
        inherit set setPaths;
        ownEntries = marketplaceEntries;
      }
    );

  declared = renderDeclared "claude-declared-settings.json" settingsTier settingsPaths;
  # User-scope MCP servers live in the global config's top-level mcpServers.
  # ownEntries upserts only the servers named here and leaves the ones the
  # user adds with `claude mcp add -s user`.
  fff = import ./fff-server.nix { inherit pkgs; };
  simlock = import ./simlock-server.nix { inherit pkgs; };
  dart = import ./dart-server.nix { inherit config pkgs; };
  decide = import ./decide-server.nix { inherit config pkgs; };
  deft = import ./deft-server.nix;
  elevenlabs = import ./elevenlabs-server.nix;
  jpiBrain = import ./jpi-brain-server.nix;
  exa = import ./exa-server.nix { inherit config; };
  context7 = import ./context7-server.nix { inherit config; };
  firecrawl = import ./firecrawl-server.nix { inherit config pkgs; };
  bearer = import ./bearer-header.nix { inherit pkgs; };
  declaredGlobalConfig = pkgs.writeText "claude-declared-global-config.json" (
    builtins.toJSON {
      set = globalConfigTier;
      ownEntries = [
        {
          path = [ "mcpServers" ];
          entries.fff = {
            type = "stdio";
            inherit (fff) command args;
          };
          entries.simlock = {
            type = "stdio";
            inherit (simlock) command args;
          };
          entries.dart = {
            type = "stdio";
            inherit (dart) command args;
          };
          entries.decide = {
            type = "stdio";
            inherit (decide) command;
          };
          entries.firecrawl = {
            type = "stdio";
            inherit (firecrawl) command args env;
          };
          entries.deft = {
            type = "http";
            inherit (deft) url;
            alwaysLoad = true;
          };
          entries.elevenlabs = {
            type = "http";
            inherit (elevenlabs) url;
          };
          # No Authorization header, so the harness signs in with OAuth.
          entries.jpi-brain = {
            type = "http";
            inherit (jpiBrain) url;
          };
          # headersHelper runs at each connection and prints the Authorization
          # header from the key file, so no key enters this file.
          entries.exa = {
            type = "http";
            inherit (exa) url;
            headersHelper = "${bearer.claudeHeaders "exa" exa}";
          };
          entries.context7 = {
            type = "http";
            inherit (context7) url;
            headersHelper = "${bearer.claudeHeaders "context7" context7}";
          };
        }
      ];
    }
  );
in
{
  # Claude Code reads agent files but never rewrites them, so unlike the merged
  # settings files each one can be a store symlink. Linking files one by one
  # rather than the directory leaves agents the user adds untouched.
  home.file.".claude/agents/advice.md".source = ./claude-agents/advice.md;

  # The per-role pstack model sheet /setup-pstack writes. Claude Code only reads
  # it, through the @ line the shared instructions render into CLAUDE.md, so a
  # store symlink is safe; rerunning /setup-pstack means editing the source.
  home.file.${pstack.sheet.path}.text = pstack.sheet.text;

  # A running session drops a stream that stalls after a network switch within
  # a minute instead of Claude Code's 180-second default, so it recovers on the
  # next request once the network recovery daemon has the Mac back online.
  home.sessionVariables =
    environmentTier
    // lib.optionalAttrs streamTimeoutEnabled {
      CLAUDE_BYTE_STREAM_IDLE_TIMEOUT_MS = "60000";
    };

  # Finder and Dock launches inherit launchd's environment, not shell exports.
  launchd.agents.claude-stream-timeout = lib.mkIf streamTimeoutEnabled {
    enable = true;
    config = {
      ProgramArguments = [
        "/bin/launchctl"
        "setenv"
        "CLAUDE_BYTE_STREAM_IDLE_TIMEOUT_MS"
        "60000"
      ];
      RunAtLoad = true;
    };
  };

  home.activation.claudeStreamTimeout = lib.mkIf (config.my.kind == "darwin") (
    lib.hm.dag.entryAfter [ "installPackages" ] ''
      if [[ ! -v DRY_RUN ]]; then
        ${
          if streamTimeoutEnabled then
            "/bin/launchctl setenv CLAUDE_BYTE_STREAM_IDLE_TIMEOUT_MS 60000"
          else
            ''
              if [[ $(/bin/launchctl getenv CLAUDE_BYTE_STREAM_IDLE_TIMEOUT_MS) == 60000 ]]; then
                /bin/launchctl unsetenv CLAUDE_BYTE_STREAM_IDLE_TIMEOUT_MS
              fi
            ''
        }
      fi
    ''
  );

  # No executable-existence guard, unlike the KDE activation blocks. Those test their
  # tool with `[ -x ]` because it comes from a package that may be absent; this
  # merger is a store path built from this module, so the test could only ever
  # be true -- and if it somehow were not, the false branch would skip the
  # merge silently, which is the opposite of what the merge must do. A refusal
  # or a missing binary both have to stop the rebuild loudly.
  # After installPackages, not merely after writeBoundary. A refusal has to
  # fail the rebuild, and an activation entry that fails stops every entry
  # ordered behind it -- from writeBoundary that would strand linkGeneration
  # and installPackages, leaving the system generation switched while the home
  # generation is not linked and packages are missing. A file another program
  # owns should not be able to do that.
  home.activation.claudeSettings = lib.hm.dag.entryAfter [ "installPackages" ] ''
    if [[ ! -v DRY_RUN ]]; then
      ${merger} \
        --label 'Claude Code' \
        --settings ${config.home.homeDirectory}/.claude/settings.json \
        --declared ${declared} \
        --ledger ${config.home.homeDirectory}/.claude/settings-ownership.json
    fi
  '';

  # Its own entry, so each merge names exactly one file and a refusal reports
  # which one. It shares claudeSettings' ordering and dry-run behavior.
  home.activation.claudeGlobalConfig = lib.hm.dag.entryAfter [ "installPackages" ] ''
    if [[ ! -v DRY_RUN ]]; then
      ${merger} \
        --label 'Claude Code' \
        --settings ${config.home.homeDirectory}/.claude.json \
        --declared ${declaredGlobalConfig} \
        --ledger ${config.home.homeDirectory}/.claude/global-config-ownership.json
    fi
  '';
}
