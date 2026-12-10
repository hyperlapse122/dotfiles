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
  documents = import ./t3code/settings.nix { inherit (config.my) t3code; };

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
in
{
  # The environment's settings carry two keyed maps the app also writes, so
  # their merge owns named entries and needs the ledger that records which ones
  # an earlier switch wrote. The other two documents declare only values the
  # app never appends to, so they merge without one.
  home.activation = {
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
  };
}
