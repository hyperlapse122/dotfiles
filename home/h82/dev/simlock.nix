{
  config,
  lib,
  pkgs,
  ...
}:
let
  darwin = config.my.kind == "darwin";
  service = import ./simlock-service.nix { inherit config pkgs; };
  merger = "${
    (import ../../../packages/agent-tools.nix { inherit pkgs; }).agentSettings
  }/bin/agent-settings";
  declared = pkgs.writeText "simlock-declared-settings.json" (builtins.toJSON service.settings);
  settings = lib.escapeShellArg "${service.dataDirectory}/config.json";
  simlock = lib.getExe service.package;
in
{
  # The Android SDK of android.nix exists on these two platforms only.
  config = lib.mkIf (darwin || pkgs.stdenv.hostPlatform.isx86_64) {
    home.packages = [ service.package ];

    # macOS declares the same service in modules/darwin/simlock.nix.
    systemd.user.services.${service.name} = lib.mkIf (!darwin) {
      Unit = {
        Description = "simlock worker daemon";
        After = [ "graphical-session.target" ];
        PartOf = [ "graphical-session.target" ];
        StartLimitIntervalSec = 0;
        # The daemon reads its configuration only when it starts.
        X-Restart-Triggers = [ "${declared}" ];
      };
      Service = {
        ExecStart = lib.concatStringsSep " " service.command;
        Environment = lib.mapAttrsToList (name: value: "${name}=${value}") service.environment;
        Restart = "on-failure";
        RestartSec = 10;
        # Emulators outlive a daemon restart, and so do their leases.
        KillMode = "process";
        TimeoutStopSec = 300;
        StandardOutput = "append:${service.logPath}";
        StandardError = "append:${service.logPath}";
      };
      Install.WantedBy = [ "graphical-session.target" ];
    };

    # Before reloadSystemd, so the daemon it starts finds the configuration and
    # the directory of its log.
    home.activation.simlockSettings =
      lib.hm.dag.entryBetween [ "reloadSystemd" ] [ "installPackages" ]
        ''
          if [[ ! -v DRY_RUN ]]; then
            ${pkgs.coreutils}/bin/install -d -m 0700 ${lib.escapeShellArg service.dataDirectory}
            simlockBefore=$(${pkgs.coreutils}/bin/cksum ${settings} 2>/dev/null || true)
            ${merger} --label simlock --settings ${settings} --declared ${declared}
            ${lib.optionalString darwin ''
              # nix-darwin loads the launchd agent before this merge, so the daemon
              # may run without these settings, or not at all on a first switch.
              if [[ $(${pkgs.coreutils}/bin/cksum ${settings}) == "$simlockBefore" ]]; then
                simlockAction=start
              else
                simlockAction=restart
              fi
              ${simlock} daemon "$simlockAction" >/dev/null \
                || echo "simlock: daemon $simlockAction failed; see ${service.logPath}" >&2
            ''}
          fi
        '';
  };
}
