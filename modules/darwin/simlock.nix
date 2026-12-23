{ config, pkgs, ... }:
let
  service = import ../../home/h82/dev/simlock-service.nix {
    config = config.home-manager.users.${config.my.user.name};
    inherit pkgs;
  };
in
{
  # simlock creates each device when it is leased, so CoreSimulator must not
  # fill the user's own device set for every new runtime. Apple does not
  # document this key. A system default is written before the Xcode step.
  system.defaults.CustomUserPreferences."com.apple.CoreSimulator".EnableDefaultSetCreation = false;

  # Declared here rather than as a Home Manager agent, which starts every
  # program through /bin/sh: simlock would read the shell as the daemon's own
  # command and report its service as broken.
  launchd.user.agents.simlock.serviceConfig = {
    Label = service.name;
    # launchd never retries a job whose program is missing. env is always there,
    # so a login before /nix is mounted is a failed run, which KeepAlive retries.
    ProgramArguments = [ "/usr/bin/env" ] ++ service.command;
    EnvironmentVariables = service.environment;
    RunAtLoad = true;
    # A stopped daemon exits 0 and stays stopped until simlock starts it again.
    KeepAlive.SuccessfulExit = false;
    # Simulators and emulators outlive a daemon restart, and so do their leases.
    AbandonProcessGroup = true;
    ExitTimeOut = 300;
    ProcessType = "Interactive";
    StandardOutPath = service.logPath;
    StandardErrorPath = service.logPath;
  };
}
