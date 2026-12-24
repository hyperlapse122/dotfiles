{
  config,
  lib,
  pkgs,
  ...
}:
let
  tools = import ../../packages/agent-tools.nix { inherit pkgs; };
  merger = "${tools.agentSettings}/bin/agent-settings";

  # T3 Code reads every file it owns under $T3CODE_HOME, which defaults to
  # ~/.t3 on both hosts, and the desktop app, the `t3` CLI, and the server the
  # app embeds all resolve the one userdata directory below it. The directory
  # is created on first use, so it need not exist before the first switch.
  stateDir = "${config.home.homeDirectory}/.t3/userdata";

  # The declarations in the merger's own shape, with this host's speech model,
  # microphone, and access posture substituted in. They live beside this module
  # because the check re-renders them from the same file to compare against
  # what activation is handed.
  documents = import ./t3code/settings.nix {
    inherit lib;
    inherit (config.my) t3code hostName;
  };

  # T3 Code rewrites all three files itself: a settings change, a window move,
  # and a saved preference each save one. A read-only store link would block
  # that, so activation assigns the declared keys over what the app wrote and
  # leaves every other key as the app left it. A refusal stops the switch, so a
  # value that cannot be applied is never reported as applied.
  merge =
    {
      label,
      file,
      document,
      ledger ? null,
    }:
    let
      # One argument per line with an explicit continuation, so a refusal names
      # the document it was reading rather than one long line in the log.
      arguments = lib.concatStringsSep " \\\n          " (
        [
          "--label ${lib.escapeShellArg label}"
          "--settings ${lib.escapeShellArg "${stateDir}/${file}"}"
          "--declared ${document}"
        ]
        ++ lib.optional (ledger != null) "--ledger ${lib.escapeShellArg ledger}"
      );
    in
    lib.hm.dag.entryAfter [ "installPackages" ] ''
      if [[ ! -v DRY_RUN ]]; then
        ${merger} ${arguments}
      fi
    '';

  render = name: document: pkgs.writeText name (builtins.toJSON document);

  speech = import ../../packages/t3code-speech.nix { inherit pkgs; };

  # Every speech model the app must find already present, so its Settings page
  # offers no download: the recognizer this host runs, the synthesizer it reads
  # aloud with, the two the pipeline loads beside them, and any this host keeps
  # on hand for a quick switch. Duplicates collapse, because a host that names
  # the same model twice needs one file.
  speechModels = lib.unique (
    [
      config.my.t3code.speech.modelId
      config.my.t3code.readAloud.model
      # Dictation loads the voice-activity detector in every session, and
      # read-aloud loads the forced aligner for word timings.
      "handy-computer/silero-vad-v6.2-gguf"
      "yashsingh1/mms-forced-aligner-gguf"
    ]
    ++ config.my.t3code.speech.models
  );

  speechDirectory = ".t3/userdata/speech";
  runtimeDirectory = "${config.home.homeDirectory}/${speechDirectory}/runtime";
  runtimeTarget = "${runtimeDirectory}/${speech.runtimeName}";
in
{
  # The desktop app writes the `t3` launcher to ~/.t3/bin on first start. Nothing
  # on NixOS puts that directory on PATH, so shells would not find `t3`.
  home.sessionPath = [ "${config.home.homeDirectory}/.t3/bin" ];

  # The models are files the app only reads from this directory: it records a
  # digest beside each one and never rewrites it, so a store link is safe, and
  # Home Manager replaces a download that is already sitting there.
  home.file = lib.listToAttrs (
    map (
      id:
      lib.nameValuePair "${speechDirectory}/models/${speech.modelFileName id}" {
        source = speech.model id;
      }
    ) speechModels
  );

  # The environment's settings carry two keyed maps the app also writes, so
  # their merge owns named entries and needs the ledger that records which ones
  # an earlier switch wrote. The other two documents declare only values the
  # app never appends to, so they merge without one.
  home.activation = {
    simlockAgentToken =
      lib.mkIf (!config.my.bootstrap && (config.my.kind == "darwin" || pkgs.stdenv.hostPlatform.isx86_64))
        (
          lib.hm.dag.entryBetween [ "t3codeSettings" "simlockSettings" ] [ "installPackages" ] ''
            if [[ ! -v DRY_RUN ]]; then
              (
                set -eo pipefail
                ${
                  if config.my.kind == "darwin" then
                    ''
                      SOPS_AGE_KEY_FILE="$HOME/.config/nix-config/age/key.txt" \
                        ${lib.getExe pkgs.sops} decrypt --extract '["agent_token"]' \
                        ${config.my.secrets.simlockFile} |
                    ''
                  else
                    ''
                      ${pkgs.coreutils}/bin/cat /run/secrets/simlock-agent |
                    ''
                }
                ${pkgs.python3}/bin/python3 ${../../scripts/simlock-agent-token} \
                  ${lib.escapeShellArg (builtins.head documents.server.own.simlockDeviceHosts).id}
              )
            fi
          ''
        );
    t3codeSettings = merge {
      label = "T3 Code";
      file = "settings.json";
      document = render "t3code-settings.json" documents.server;
      ledger = "${stateDir}/t3code-ownership.json";
    };
    t3codeClientSettings = merge {
      label = "T3 Code client";
      file = "client-settings.json";
      document = render "t3code-client-settings.json" documents.client;
    };
    t3codeDesktopSettings = merge {
      label = "T3 Code desktop";
      file = "desktop-settings.json";
      document = render "t3code-desktop-settings.json" documents.desktop;
    };

    # The runtime is a directory the app would extract itself, and one is
    # already there on a machine that pressed its download button once. Home
    # Manager refuses to replace a real directory with a link, so the switch
    # stages the link here instead, and the app's own check -- the marker file
    # beside the library -- finds the store copy installed.
    t3codeSpeechRuntime = lib.hm.dag.entryAfter [ "installPackages" ] ''
      if [[ ! -v DRY_RUN ]]; then
        ${pkgs.coreutils}/bin/mkdir -p ${lib.escapeShellArg runtimeDirectory}
        ${pkgs.coreutils}/bin/rm -rf ${lib.escapeShellArg runtimeTarget}
        ${pkgs.coreutils}/bin/ln -sfn ${speech.runtime} ${lib.escapeShellArg runtimeTarget}
      fi
    '';
  };
}
