{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  tools = import ../../../packages/agent-tools.nix { inherit pkgs; };
  authSync = "${tools.ompAuthSync}/bin/omp-auth-sync";
  merger = "${tools.agentSettings}/bin/agent-settings";
  agentDirectory = "${config.home.homeDirectory}/.omp/agent";

  fff = import ./fff-server.nix { inherit pkgs; };
  decide = import ./decide-server.nix { inherit config pkgs; };
  deft = import ./deft-server.nix;

  # The pstack plugin reads this sheet for the routing toggle, while the pstack
  # skills read its role lines and pass them as per-call task models. omp never
  # rewrites the sheet, so a store symlink is safe.
  pstackModels = import ./omp/pstack-models.nix;
  pstackSheet = pkgs.writeText "pstack-models.md" pstackModels.text;
  declaredMcp = pkgs.writeText "omp-declared-mcp.json" (
    builtins.toJSON {
      ownEntries = [
        {
          path = [ "mcpServers" ];
          entries = {
            fff = {
              type = "stdio";
              inherit (fff) command args;
            };
            decide = {
              type = "stdio";
              inherit (decide) command;
            };
            deft = {
              type = "http";
              inherit (deft) url;
            };
          };
        }
      ];
    }
  );
  keyDirectory = config.my.secrets.stateDir;
  providerKeyFiles = {
    synthetic = "synthetic_api_key";
    openrouter = "openrouter_api_key";
    exa = "exa_api_key";
  };
in
{
  imports = [ inputs.omp.homeManagerModules.default ];

  programs.omp = {
    enable = true;
    # The release binary pinned in packages/omp-release.json; the module's
    # default builds omp from source.
    package = import ../../../packages/omp.nix { inherit pkgs; };
    settings = {
      # The pstack role sheet in ./omp/pstack-models.nix overrides the model
      # for each task call. These are the session defaults behind it.
      # Artificial Analysis v5.0.2 puts DeepSeek max first on FrontierCode and
      # Kimi max first on overall engineering, so DeepSeek carries the code and
      # fast tiers while Kimi carries the planning and slow tiers. gpt-oss stays
      # on the latency-bound tiny and widget roles.
      modelRoles = {
        default = "synthetic/hf:deepseek-ai/DeepSeek-V4.1-Flash-1017:max";
        smol = "synthetic/hf:deepseek-ai/DeepSeek-V4.1-Flash-1017:high";
        slow = "synthetic/hf:moonshotai/Kimi-K3.1-Pro:max";
        vision = "synthetic/hf:thinkingmachines/Inkling-2-Mini:low";
        plan = "synthetic/hf:moonshotai/Kimi-K3.1-Pro:max";
        commit = "synthetic/hf:deepseek-ai/DeepSeek-V4.1-Flash-1017:high";
        tiny = "synthetic/hf:openai/gpt-oss-120b:low";
        memory = "synthetic/hf:thinkingmachines/Inkling-2-Mini:low";
        task = "synthetic/hf:deepseek-ai/DeepSeek-V4.1-Flash-1017:max";
        advisor = "synthetic/hf:deepseek-ai/DeepSeek-V4.1-Flash-1017:max";
        widget = "synthetic/hf:openai/gpt-oss-120b:low";
        image = "openrouter/bytedance-seed/seedream-5-5";
        web = "web/synthetic";
        speech = "local/phonon-31m";
        dictation = "local/whisper-large-v3-turbo";
        judge = "ollama/clef-flash:latest,synthetic/hf:thinkingmachines/Inkling-2-Mini";
        # Per-call grants for the pstack arena and interrogate panels. A
        # per-call model must already be a value of a configured role, so these
        # add the panel's GLM and Qwen seats without changing a built-in role.
        pstack-panel-glm = "synthetic/hf:zai-org/GLM-5.3:max";
        pstack-panel-qwen = "synthetic/hf:Qwen/Qwen3.8-27B:xhigh";
      };
      # pstack selects a model per task call from its role sheet. The
      # allow-list bounds those calls to the models that sheet names.
      task.perCallModel = "on";
      task.perCallModelAllow = [
        "synthetic/hf:deepseek-ai/DeepSeek-V4.1-Flash-1017"
        "synthetic/hf:moonshotai/Kimi-K3.1-Pro"
        "synthetic/hf:zai-org/GLM-5.3"
        "synthetic/hf:Qwen/Qwen3.8-27B"
      ];
      retry.fallbackChains = {
        image = [ ];
        web = [ ];
        speech = [ ];
        dictation = [ ];
        judge = [ "synthetic/hf:thinkingmachines/Inkling-2-Mini" ];
      };
      mnemopi = {
        embeddingModel = "qwen3-embedding:8b";
        embeddingApiUrl = "http://127.0.0.1:11434/v1";
        embeddingQueryPrefix = "Instruct: Given a question, retrieve stored memories that answer it\nQuery: ";
      };
      # Synthetic serves every chat role; OpenRouter stays for the image role
      # and local Ollama for the judge. omp has no provider allow-list, so this
      # turns off each other provider that keys stored by earlier generations
      # or an owner login would otherwise make usable.
      disabledProviders = [
        "anthropic"
        "opencode-go"
        "openai"
      ];
      defaultThinkingLevel = "auto";
      composer.shape = "band";
      composer.tokenRate = true;
      composer.predictionAlternatives = false;
      theme.dark = "titanium";
      theme.light = "light";
      update.auto = false;
      symbolPreset = "nerd";
      # Records the completed setup wizard; omp reruns the wizard while this
      # is below its own setup version, and the declared file replaces the
      # value omp writes on each switch.
      setupVersion = 3;
      statusLine.sessionAccent = true;
      statusLine.transparent = false;
      terminal.showProgress = false;
      tui.textSizing = true;
      tui.hyperlinks = "auto";
      tui.tight = false;
      tui.imeSafeCursor = true;
      display.shimmer = "kitt";
      display.subagentLivePreview = false;
      title.icons = "boring";
      spelling.autocomplete = "smollm";
      stt.enabled = false;
      startup.checkUpdate = false;
      power.sleepPrevention = "idle";
      compaction.idleEnabled = true;
      ttsr.contextMode = "keep";
      astGrep.enabled = true;
      speechgen.enabled = true;
      generate_image.enabled = true;
      computer.enabled = true;
      github.enabled = true;
      security.enabled = true;
      disassembler.backend = "ghidra";
      todo.reminders = false;
      secrets.enabled = true;
    };
  };

  # omp's pstack plugin reads this file for the routing toggle, while the
  # pstack skills read its role lines and pass them as per-call task models.
  # Home Manager owns it, so a later /setup-pstack cannot rewrite the choices.
  home.file.${pstackModels.path}.source = pstackSheet;

  # omp rewrites mcp.json itself (`/mcp add`, `/mcp enable`, `/mcp disable`), and
  # the upstream module has no MCP option, so activation upserts only the
  # servers declared here and leaves the ones the owner adds. A read-only store
  # link would block those commands. A server dropped from this list leaves at
  # the next switch; one the owner disabled by hand (`enabled: false` on a
  # declared entry) is restored, while a name in the top-level
  # `disabledServers` list stays. A failed merge stops the switch.
  home.activation.ompMcp = lib.hm.dag.entryAfter [ "installPackages" ] ''
    if [[ ! -v DRY_RUN ]]; then
      ${merger} --label omp \
        --settings ${lib.escapeShellArg "${agentDirectory}/mcp.json"} \
        --declared ${declaredMcp} \
        --ledger ${lib.escapeShellArg "${agentDirectory}/mcp-ownership.json"}
    fi
  '';

  # NixOS runs the same import after SOPS publication, without waiting for
  # Home Manager.
  home.activation.ompAuth = lib.mkIf (config.my.kind == "darwin" && !config.my.bootstrap) (
    lib.hm.dag.entryAfter [ "nixConfigSecretsPublish" "ompConfig" ] ''
      if [[ ! -v DRY_RUN ]]; then
        ${authSync} --omp ${config.programs.omp.package}/bin/omp ${
          lib.escapeShellArgs (
            lib.concatLists (
              lib.mapAttrsToList (provider: file: [
                "--credential"
                "${provider}=${keyDirectory}/${file}"
              ]) providerKeyFiles
            )
          )
        }
      fi
    ''
  );
}
