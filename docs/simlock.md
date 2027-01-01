# Device leases with simlock

[simlock](https://github.com/callstackincubator/simlock) creates iOS Simulators and Android Emulators on demand and leases each one to a single agent. It runs on this machine only: the daemon listens on `127.0.0.1:4701`, its npm version check is off, and it needs no account. NixOS offers Android only.

- `home/h82/dev/simlock-service.nix` defines the daemon, its environment, and the settings that activation merges into `~/.simlock/config.json`. Other keys in that file stay as you set them.
- `home/h82/dev/simlock.nix` installs the command and the systemd user service. `modules/darwin/simlock.nix` declares the launchd agent.
- `packages/simlock.nix` and `packages/agent-device.nix` pin the two npm releases. The scheduled update moves both.

On macOS, `modules/darwin/simlock.nix` also sets `EnableDefaultSetCreation` to false in `com.apple.CoreSimulator`, so a new iOS runtime no longer fills Xcode's device list with default simulators. simlock keeps its devices in `~/.simlock/devices`, so Xcode does not list them. To run on a simulator from Xcode, create one under **Window > Devices and Simulators**.

On NixOS, the worker starts after the graphical session imports its display environment and stops when that session ends. On macOS, the service starts at login.

For a headless Linux login, start the worker on demand with `simlock daemon start`. If the emulator needs a display for host rendering, run `simlock config set android.emulator.gpu software` and restart the worker. Home Manager preserves that setting.

`simlock daemon status`, `stop`, `start`, and `restart` act on it. Do not run `simlock daemon install` or `uninstall`, because they replace or remove the service file that the configuration owns.

## Runtimes and system images

`downloads.policy` is `never`, so simlock refuses every download with `DOWNLOADS_DISABLED`. The setting has no per-platform form.

- **iOS:** add a runtime in Xcode under **Settings > Components**, or run `xcodebuild -downloadPlatform iOS`.
- **Android:** add the system image to `packages/android-sdk-repo.json` and switch.

## T3 Code

Home Manager owns the entire Simlock pool list. Each machine has one pool at `http://127.0.0.1:4701`. Linked environments distinguish `Simlock (MS-7D91)` (`simlock-ms-7d91`) from `Simlock (MacBook-Pro-Mac17-9)` (`simlock-macbook-pro-mac17-9`).

Each pool allows up to 20 concurrent leases, the maximum T3 Code supports. Each lease lasts up to 60 minutes. Host capacity can limit how many devices run at once.

Each production host needs `secrets/hosts/<host>/simlock.yaml` encrypted to its own age recipient. Its `agent_token` is `slk_` followed by 32 random bytes encoded as unpadded base64url. To provision or rotate it, set `host` to the host directory name and run from the repository root with the host's SOPS rule in place:

```sh
(
  set -eu
  file="secrets/hosts/$host/simlock.yaml"
  tmp=$(mktemp)
  trap 'rm -f "$tmp"' EXIT
  python3 -c 'import secrets; print("agent_token: slk_" + secrets.token_urlsafe(32))' |
    sops encrypt --filename-override "$file" --input-type yaml --output-type yaml /dev/stdin > "$tmp"
  grep -q '^agent_token: ENC\[' "$tmp"
  mv "$tmp" "$file"
)
```

On switch, sops-nix supplies the token on NixOS. On macOS, Home Manager decrypts it with the user's age identity. Activation writes owner-only files for the daemon and T3 Code. Bootstrap skips provisioning. T3 Code 0.1.17 uses a binary file named after the encoded host ID and field. Check this format when updating T3 Code.

The Nix patch checks the file on each new HTTP authentication and grants only the agent role. Rotation takes effect on the next switch. Existing sessions may remain connected. If T3 Code has cached the old credential, reconnect the pool. This key is independent of the daemon's token database. After migrating, revoke any previously issued manual token once the new pool works.

The first device of a model takes about a minute to open. A device is wiped when its lease ends.

To revoke a manually issued token, run `simlock token list`, then `simlock token revoke <token-id>`.
