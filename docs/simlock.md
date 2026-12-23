# Device leases with simlock

[simlock](https://github.com/callstackincubator/simlock) creates iOS Simulators and Android Emulators on demand and leases each one to a single agent. It runs on this machine only: the daemon listens on `127.0.0.1:4701`, its npm version check is off, and it needs no account. NixOS offers Android only.

- `home/h82/dev/simlock-service.nix` defines the daemon, its environment, and the settings that activation merges into `~/.simlock/config.json`. Other keys in that file stay as you set them.
- `home/h82/dev/simlock.nix` installs the command and the systemd user service. `modules/darwin/simlock.nix` declares the launchd agent.
- `packages/simlock.nix` and `packages/agent-device.nix` pin the two npm releases. The scheduled update moves both.

On macOS, `modules/darwin/simlock.nix` also sets `EnableDefaultSetCreation` to false in `com.apple.CoreSimulator`, so a new iOS runtime no longer fills Xcode's device list with default simulators. simlock keeps its devices in `~/.simlock/devices`, so Xcode does not list them. To run on a simulator from Xcode, create one under **Window > Devices and Simulators**.

The service starts at login. `simlock daemon status`, `stop`, `start`, and `restart` act on it. Do not run `simlock daemon install` or `uninstall`, because they replace or remove the service file that the configuration owns.

## Runtimes and system images

`downloads.policy` is `never`, so simlock refuses every download with `DOWNLOADS_DISABLED`. The setting has no per-platform form.

- **iOS:** add a runtime in Xcode under **Settings > Components**, or run `xcodebuild -downloadPlatform iOS`.
- **Android:** add the system image to `packages/android-sdk-repo.json` and switch.

## T3 Code

The configuration turns on **Simlock device hosts (alpha)**. Add the host once on each machine, because its token is a secret and stays out of the repository:

1. Run `simlock token create --role agent --label t3-code` and copy the value of `secret`.
2. In T3 Code, open **Settings > Devices** and add a Simlock pool with the URL `http://127.0.0.1:4701` and the token.

T3 Code keeps the token in its own secret store. The first device of a model takes about a minute to open. A device is wiped when its lease ends.

To revoke the token, run `simlock token list`, then `simlock token revoke <token-id>`.
