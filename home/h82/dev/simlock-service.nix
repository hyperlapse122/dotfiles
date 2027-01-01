# The simlock daemon as a login service, shared by the systemd unit
# (simlock.nix) and the launchd agent (modules/darwin/simlock.nix).
#
# The name, the location of the service file, and a command line of Node and
# main.js are the ones `simlock daemon install` writes. simlock looks its
# service up by them, so `simlock daemon start`, `stop`, and `restart`, and a
# command that finds no daemon, all go through this service instead of starting
# a second daemon beside it.
{ config, pkgs }:
let
  inherit (pkgs) lib;
  darwin = config.my.kind == "darwin";
  package = import ../../../packages/simlock.nix { inherit pkgs; };
  agentDevice = import ../../../packages/agent-device.nix { inherit pkgs; };
  dataDirectory = "${config.home.homeDirectory}/.simlock";
  androidHome = config.home.sessionVariables.ANDROID_HOME;
in
{
  inherit package dataDirectory;
  name = "com.callstack.simlock.worker";
  command = [
    (lib.getExe pkgs.nodejs_24)
    "${package}/lib/node_modules/simlock/dist/daemon/main.js"
  ];
  logPath = "${dataDirectory}/daemon.log";
  # The daemon finds the platform tools once, when it starts, and a service
  # does not read the shell's variables.
  environment =
    lib.optionalAttrs (!config.my.bootstrap) {
      SIMLOCK_AGENT_TOKEN_FILE = "${dataDirectory}/t3-agent.token";
    }
    // {
      ANDROID_HOME = androidHome;
      ANDROID_SDK_ROOT = androidHome;
      JAVA_HOME = "${config.programs.java.package.home}";
      PATH = lib.concatStringsSep ":" (
        [
          (lib.makeBinPath [
            pkgs.nodejs_24
            config.programs.java.package
          ])
          "${androidHome}/platform-tools"
          "${androidHome}/emulator"
        ]
        ++ (
          if darwin then
            [
              "/usr/bin"
              "/bin"
              "/usr/sbin"
              "/sbin"
            ]
          else
            [
              (lib.makeBinPath [
                pkgs.bash
                pkgs.coreutils
                pkgs.gawk
                pkgs.gnused
                pkgs.procps
              ])
            ]
        )
      );
    };

  # simlock rewrites its configuration file, so activation merges these leaves
  # into it. `never` refuses both `component install` and a lease that asks for
  # a download: Android system images come from packages/android-sdk-repo.json,
  # and iOS runtimes from Xcode. T3 Code's device hosts need the capabilities.
  settings = {
    setPaths =
      lib.mapAttrsToList
        (path: value: {
          path = lib.splitString "." path;
          inherit value;
        })
        (
          {
            "update.check" = false;
            "downloads.policy" = "never";
            "capabilities.agent-device.enabled" = true;
            "capabilities.agent-device.command" = agentDevice.script;
            "capabilities.stream.enabled" = true;
            "capabilities.input.enabled" = true;
          }
          // lib.optionalAttrs (!darwin) {
            "android.emulator.gpu" = "software";
          }
        );
  };
}
