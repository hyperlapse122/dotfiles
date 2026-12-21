{
  config,
  pkgs,
  lib,
  ...
}:
let
  pstack = import ./pstack/codex.nix;
  merger = "${
    (import ../../../packages/agent-tools.nix { inherit pkgs; }).agentSettings
  }/bin/agent-settings";

  # Codex owns ~/.codex/config.toml and rewrites it at runtime -- trusting a
  # project, `codex plugin add`, and its own settings all write there -- so a
  # read-only store symlink cannot live there. Activation assigns these keys
  # and leaves everything else as Codex wrote it.
  #
  # Every update key, not only the startup check: nixpkgs patches off
  # daemon_auto_start, and the feature table keeps updates, apps, memories, and
  # Computer Use off wherever Codex reads this file, including T3 Code's
  # Codex instance, which shares ~/.codex.
  declaredPaths = [
    {
      path = [ "model" ];
      value = "gpt-6.3-astra";
    }
    {
      # gpt-6.3-astra's default reasoning level in the bundled catalog is low.
      path = [ "model_reasoning_effort" ];
      value = "low";
    }
    {
      path = [ "service_tier" ];
      value = "default";
    }
    {
      path = [
        "agents"
        "default_subagent_model"
      ];
      value = "gpt-6.1-terra";
    }
    {
      path = [
        "agents"
        "default_subagent_reasoning_effort"
      ];
      value = "medium";
    }
    {
      path = [ "check_for_update_on_startup" ];
      value = false;
    }
    {
      path = [
        "features"
        "in_app_updates"
      ];
      value = false;
    }
    {
      path = [
        "features"
        "daemon_auto_start"
      ];
      value = false;
    }
    {
      path = [
        "features"
        "apps"
      ];
      value = false;
    }
    {
      path = [
        "features"
        "memories"
      ];
      value = false;
    }
    {
      path = [
        "features"
        "computer_use"
      ];
      value = false;
    }
    # The computer_use feature flag alone leaves the cua_repl MCP server, with
    # its computer surface, that the unified-computer-use plugin starts. The
    # ChatGPT desktop app installs and enables both plugins here.
    {
      path = [
        "plugins"
        "computer-use@openai-bundled"
        "enabled"
      ];
      value = false;
    }
    {
      path = [
        "plugins"
        "unified-computer-use@openai-bundled"
        "enabled"
      ];
      value = false;
    }
  ];

  # MCP servers are tables under mcp_servers, beside ones Codex apps and
  # `codex mcp add` write there, so ownEntries upserts only the declared ones.
  # The T3 Code Codex instance shares this file through homePath ~/.codex.
  nodeRepl = import ../../../packages/node-repl.nix { inherit pkgs; };
  fff = import ./fff-server.nix { inherit pkgs; };
  decide = import ./decide-server.nix { inherit config pkgs; };
  firecrawl = import ./firecrawl-server.nix { inherit config pkgs; };
  deft = import ./deft-server.nix;
  jpiBrain = import ./jpi-brain-server.nix;
  secondBrain = import ./second-brain-server.nix;
  exa = import ./exa-server.nix { inherit config; };
  context7 = import ./context7-server.nix { inherit config; };
  figma = import ./figma-server.nix { inherit config; };
  bearer = import ./bearer-header.nix { inherit pkgs; };

  # exa and context7 use the same JSON headers helper format Codex documents,
  # so the key stays out of the store and the configuration file.
  declared = pkgs.writeText "codex-declared-settings.json" (
    builtins.toJSON {
      setPaths = declaredPaths;
      ownEntries = [
        {
          path = [ "mcp_servers" ];
          entries = {
            fff = {
              inherit (fff) command args;
            };
            decide = {
              inherit (decide) command;
              tool_timeout_sec = decide.timeout;
              # Codex filters the environment of stdio servers. These variables
              # select the same socket and client settings as the human CLI.
              env_vars = [
                "XDG_RUNTIME_DIR"
                "XDG_CACHE_HOME"
                "XDG_CONFIG_HOME"
                "DECIDE_SOCKET"
                "DECIDE_MODEL"
                "DECIDE_TIMEOUT"
              ];
            };
            firecrawl = {
              inherit (firecrawl) command args env;
            };
            deft = {
              inherit (deft) url;
            };
            jpi-brain = {
              inherit (jpiBrain) url;
            };
            second-brain = {
              inherit (secondBrain) url;
            };
            exa = {
              inherit (exa) url;
              http_headers_helper = "${bearer.claudeHeaders "exa" exa}";
            };
            context7 = {
              inherit (context7) url;
              http_headers_helper = "${bearer.claudeHeaders "context7" context7}";
            };
            figma = {
              inherit (figma) url;
            };
          }
          // lib.optionalAttrs (pkgs.stdenv.hostPlatform.system == "x86_64-linux") {
            node_repl.command = lib.getExe nodeRepl;
          };
        }
      ];
    }
  );

  # Codex trusts projects by exact path. The checkouts live under ~/src, and
  # T3 Code worktrees under ~/.t3/worktrees, so activation discovers them at
  # apply time instead of freezing a path list in Nix. Entries from a previous
  # apply are pruned through a ledger; entries trusted by hand stay untouched.
  projectTrusts = pkgs.writeScript "codex-project-trusts" ''
    #!${pkgs.python3}/bin/python3
    import json
    import os
    import subprocess
    import sys
    import tempfile

    home, merger, settings, ledger = sys.argv[1:]
    roots = [
        os.path.join(home, "src"),
        os.path.join(home, ".t3", "worktrees"),
    ]
    repositories = set()
    for root in roots:
        if not os.path.isdir(root):
            continue
        for directory, subdirectories, files in os.walk(root):
            if ".git" in subdirectories or ".git" in files or ".jj" in subdirectories:
                repositories.add(os.path.abspath(directory))
            subdirectories[:] = [
                name
                for name in subdirectories
                if name not in (".git", ".jj", "node_modules", "target", ".venv", ".direnv")
            ]

    declared = {
        "ownEntries": [
            {
                "path": ["projects"],
                "entries": {
                    path: {"trust_level": "trusted"}
                    for path in sorted(repositories)
                },
            }
        ]
    }
    with tempfile.TemporaryDirectory(prefix="codex-project-trusts-") as temporary:
        document = os.path.join(temporary, "declared.json")
        with open(document, "w", encoding="utf-8") as stream:
            json.dump(declared, stream)
        raise SystemExit(
            subprocess.call(
                [
                    merger,
                    "--format",
                    "toml",
                    "--label",
                    "Codex project trusts",
                    "--settings",
                    settings,
                    "--declared",
                    document,
                    "--ledger",
                    ledger,
                ]
            )
        )
  '';

  stateDirectory = "${config.home.homeDirectory}/.codex";
in
{
  home.packages = [ pkgs.codex ];
  home.file.${pstack.path}.text = pstack.text;

  # No executable-existence guard; ordered after installPackages as on
  # claudeSettings in claude.nix: a refusal must fail the rebuild loudly
  # without stranding linkGeneration or installPackages behind it.
  home.activation.codexSettings = lib.hm.dag.entryAfter [ "installPackages" ] ''
    if [[ ! -v DRY_RUN ]]; then
      ${merger} \
        --format toml \
        --label Codex \
        --settings ${lib.escapeShellArg "${stateDirectory}/config.toml"} \
        --declared ${declared} \
        --ledger ${lib.escapeShellArg "${stateDirectory}/config-ownership.json"}
    fi
  '';

  # Its own entry, so the trust ledger and the settings ledger never overwrite
  # each other. It runs after codexSettings so the settings file and its parent
  # directory exist before the trust merge opens them.
  home.activation.codexProjectTrusts = lib.hm.dag.entryAfter [ "codexSettings" ] ''
    if [[ ! -v DRY_RUN ]]; then
      ${projectTrusts} \
        ${lib.escapeShellArg config.home.homeDirectory} \
        ${merger} \
        ${lib.escapeShellArg "${stateDirectory}/config.toml"} \
        ${lib.escapeShellArg "${stateDirectory}/config-trusts-ownership.json"}
    fi
  '';
}
