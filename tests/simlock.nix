/*
  Check interface:

    import ./tests/simlock.nix { inherit pkgs self darwinFixtures; }

  Asserts, on every NixOS and macOS configuration with the pinned Android SDK:

  - the service file sits where simlock looks its own service up, and its
    command is Node followed by main.js (after /usr/bin/env on macOS). Any
    other form makes simlock report a broken service and start a second daemon.
  - a daemon that was stopped stays stopped, and one that failed starts again.
  - the settings merge writes `downloads.policy = "never"`, and simlock accepts
    every declared key.

  And that the pinned agent-device speaks the RPC protocol the pinned simlock
  asks for, because simlock turns the capability off when they differ.
*/
{
  pkgs,
  self,
  darwinFixtures,
}:
let
  inherit (pkgs) lib;
  label = "com.callstack.simlock.worker";
  users = import ./lib/configurations.nix { inherit pkgs self; };
  simlock = import ../packages/simlock.nix { inherit pkgs; };
  agentDevice = import ../packages/agent-device.nix { inherit pkgs; };
  plain = builtins.unsafeDiscardStringContext;
  isDaemon =
    command:
    lib.length command == 2
    && lib.hasSuffix "/bin/node" (lib.elemAt command 0)
    && lib.hasSuffix "/lib/node_modules/simlock/dist/daemon/main.js" (lib.elemAt command 1);

  linux = map (
    entry:
    let
      unit = entry.user.systemd.user.services.${label} or { };
      service = unit.Service or { };
    in
    {
      inherit (entry) name;
      ok =
        isDaemon (lib.splitString " " (plain (toString (service.ExecStart or ""))))
        && (service.Restart or "") == "on-failure"
        && (service.KillMode or "") == "process"
        && (unit.Install.WantedBy or [ ]) == [ "graphical-session.target" ]
        && lib.elem "graphical-session.target" (unit.Unit.After or [ ])
        && lib.elem "graphical-session.target" (unit.Unit.PartOf or [ ]);
    }
  ) users.userEntries;

  darwin = map (
    entry:
    let
      agent = entry.host.config.launchd.user.agents.simlock.serviceConfig or { };
      command = map plain (agent.ProgramArguments or [ "" ]);
    in
    {
      inherit (entry) name;
      ok =
        (agent.Label or "") == label
        && lib.head command == "/usr/bin/env"
        && isDaemon (lib.tail command)
        && (agent.RunAtLoad or false)
        && (agent.KeepAlive.SuccessfulExit or null) == false
        && (agent.AbandonProcessGroup or false)
        &&
          (entry.host.config.system.defaults.CustomUserPreferences."com.apple.CoreSimulator".EnableDefaultSetCreation
            or null
          ) == false;
    }
  ) darwinFixtures;

  wrong = map (entry: entry.name) (lib.filter (entry: !entry.ok) (linux ++ darwin));
  settings =
    (import ../home/h82/dev/simlock-service.nix {
      inherit pkgs;
      config = {
        my.kind = "nixos";
        my.bootstrap = false;
        home.homeDirectory = "/home/test";
        home.sessionVariables.ANDROID_HOME = "/home/test/sdk";
        programs.java.package = pkgs.jdk;
      };
    }).settings;
  merger = (import ../packages/agent-tools.nix { inherit pkgs; }).agentSettings;
in
pkgs.runCommand "simlock-tests"
  {
    nativeBuildInputs = [
      pkgs.jq
      pkgs.nodejs_24
      pkgs.python3
    ];
  }
  ''
    ${lib.optionalString (wrong != [ ]) ''
      echo "simlock's service or simulator default is missing or malformed on: ${toString wrong}" >&2
      exit 1
    ''}
    export HOME=$PWD/home SIMLOCK_HOME=$PWD/home/.simlock
    mkdir -p "$SIMLOCK_HOME"
    # A key the user set stays.
    echo '{"android":{"emulator":{"gpu":"auto"}},"downloads":{"policy":"always"},"lease":{"maxTtlMs":7200000}}' > "$SIMLOCK_HOME/config.json"
    ${merger}/bin/agent-settings --label simlock --settings "$SIMLOCK_HOME/config.json" \
      --declared ${pkgs.writeText "simlock-declared.json" (builtins.toJSON settings)}
    jq -e '.android.emulator.gpu == "auto"' "$SIMLOCK_HOME/config.json" >/dev/null || {
      echo "the settings merge overwrote the configured Android renderer" >&2
      exit 1
    }
    jq -e '.downloads.policy == "never" and .lease.maxTtlMs == 7200000' "$SIMLOCK_HOME/config.json" >/dev/null || {
      echo "the merge did not apply the download policy, or dropped a user key" >&2
      exit 1
    }

    want=$(sed -n 's/.*AGENT_DEVICE_RPC_PROTOCOL_VERSION = \([0-9]*\);.*/\1/p' \
      ${simlock}/lib/node_modules/simlock/dist/agent-device/shared/compatibility.js)
    [ -n "$want" ] || { echo "simlock no longer states its agent-device protocol" >&2; exit 1; }
    grep -rqF "rpcProtocolVersion:$want" ${agentDevice}/lib/node_modules/agent-device/dist/src || {
      echo "agent-device ${agentDevice.version} does not speak RPC protocol $want, which simlock ${simlock.version} needs" >&2
      exit 1
    }
    python3 ${./simlock-agent-token.py} \
      ${simlock}/lib/node_modules/simlock/dist/daemon/main.js \
      ${../scripts/simlock-agent-token}
    touch "$out"
  ''
