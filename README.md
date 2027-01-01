# dotfiles

A Nix flake configuring the owner's two personal machines from one repository:

- **`MS-7D91`** (`x86_64-linux`, NixOS): bare-metal desktop workstation running KDE Plasma 6 on Wayland, `nixos-unstable`, LUKS2 + Btrfs via disko, Secure Boot via Lanzaboote, and the proprietary NVIDIA driver.
- **`MacBook-Pro-Mac17-9`** (`aarch64-darwin`, `nix-darwin`): Apple silicon MacBook Pro (M5 Pro, model identifier `Mac17,9`), combining `nix-darwin`, Home Manager, and `nix-homebrew` in one system profile.

Every directory under `hosts/` is a host: the flake builds a production `<host>` output and a secret-free `<host>-bootstrap` output for each (`nixosConfigurations` on NixOS, `darwinConfigurations` on macOS), from one shared profile per OS plus the traits the host declares.

On the NixOS host (`MS-7D91`), apply from the checkout:

```sh
nr switch
```

(Or run `sudo nixos-rebuild switch --flake .#MS-7D91`.) After initial installation and age-key recovery, this applies the NixOS system, Home Manager configuration, `sops-nix` secrets, KWallet-backed desktop SSH key (`~/.ssh/id_ed25519_nix_config`), and `gh`/`glab` authentication files together. Three YubiKeys carry the same OpenPGP signing and encryption key (`keys/signing.asc`), each under its own PIN; any one of them handles Git signing and bootstrap age-identity recovery. Routine rebuilds use the local age identity at `/var/lib/sops-nix/key.txt`, protected by LUKS2 disk encryption.

On the macOS host (`MacBook-Pro-Mac17-9`), apply from the checkout:

```sh
nr switch
```

`nr switch` builds `darwinConfigurations.MacBook-Pro-Mac17-9.system` as the invoking user, registers `/nix/var/nix/profiles/system`, and activates the system and Home Manager layers through `sudo`. The first bootstrap apply installs Homebrew and the declared formulae and casks; production switches use the user-owned age identity at `~/.config/nix-config/age/key.txt` (protected by FileVault) to provision Xcode via `xcodes`, configure the TLS inspection CA bundle, and publish the CLI tokens and host SSH key. See [macOS hosts](docs/macos.md) for first setup and everyday use.

## Hosts

| Host | OS / System | Machine |
| --- | --- | --- |
| `MS-7D91` | NixOS (`x86_64-linux`) | MSI MS-7D91 desktop (Intel i7-13700F, NVIDIA GeForce RTX 3060, Samsung 980 PRO 1 TB NVMe + 2 TB SATA HDD) |
| `MacBook-Pro-Mac17-9` | macOS (`aarch64-darwin`, `nix-darwin`) | Apple silicon MacBook Pro (M5 Pro, model identifier `Mac17,9`) |

[Adding a host](docs/adding-a-host.md) covers adding another NixOS or macOS machine.

## Included tools

- **Google Chrome** opens web links on both platforms and is pinned in the macOS Dock and KDE taskbar. Firefox Developer Edition is also available. On NixOS, its first launch downloads the Korean build from Mozilla into `~/.local/opt/firefox-developer-edition`.
- **Shell and terminal**: zsh (with Prezto modules and extra completions), Ghostty (`Jetendard` font stack), `gh`, `glab`, `ghq` (`~/src`), `ripgrep`, `fd`, `bat`, `eza`, `fzf`, `jq`, `yq-go`, `direnv`, and `mise`.
- **Fonts**: Pretendard (`Pretendard` and `Pretendard Variable`), Jetendard, D2Coding and D2Coding Nerd Font, Monoplex KR Nerd, Kopub, Nanum Square Round, Noto Sans/Serif CJK, and Twemoji.
- **Security and signing**: GnuPG with `gpg-git` (card-status wakeup wrapper) and `dotfiles-pinentry` (`packages/pinentry-keyring.nix`), which stores each YubiKey's OpenPGP user PIN in Secret Service (`kdewallet`) on NixOS or the macOS Keychain under `dotfiles.pinentry.openpgp` (`yubikey:<serial>:user`) and falls back to `pinentry-qt` or `pinentry_mac`. 1Password GUI and CLI, Kleopatra (NixOS), and `sops` + `age`.
- **Coding agents and orchestration**:
  - **Codex** (`packages/codex.nix`, declared in `home/h82/agents/codex.nix`), installed from OpenAI’s stable GitHub releases with its settings, project trusts, shared instructions, skills, and the `fff`, `simlock`, `dart`, `decide`, `firecrawl`, `deft`, `elevenlabs`, `jpi-brain`, `exa`, `context7`, `figma`, and `node_repl` MCP servers merged into `~/.codex/config.toml`. A switch trusts the git checkouts under `~/src` and `~/.t3/worktrees`; T3 Code's Codex provider shares `~/.codex`.
  - **Claude Code** (`packages/claude-code.nix`) and **Claude Desktop** (`packages/claude-desktop.nix` on NixOS, Homebrew cask on macOS). Scalar preferences (`language = "korean"`, `theme = "auto"`, notifications, cleanup retention, `disableClaudeAiConnectors = true`, `worktree.baseRef = "head"`) and the `fff`, `simlock`, `dart`, `decide`, `firecrawl`, `deft`, `elevenlabs`, `jpi-brain`, `exa`, and `context7` MCP servers are merged into `~/.claude/settings.json` and `~/.claude.json`; `model = "opus[1m]"` and `effortLevel = "medium"` are declared too, so a rebuild resets a `/model` or `/effort` choice. `CLAUDE_CODE_DISABLE_ADVISOR_TOOL = "1"` switches the advisor off. In its place, a read-only `advice` subagent (`home/h82/agents/claude-agents/advice.md`, linked to `~/.claude/agents/advice.md`) gives a second opinion on `fable` at `medium` effort: the main model calls it before committing to an approach, a plan, or a non-obvious diagnosis, or when you ask, with no call cap and at most 20 turns per call.
  - **Orca** (`packages/orca.nix`, `home/h82/orca.nix`), the AI coding-agent IDE, installed from the upstream GitHub release on both platforms: the deb on NixOS, where the CLI is `orca-ide` so it never shadows the GNOME Orca screen reader, and the signed app bundle on macOS, where the CLI is `orca`. One pin in `packages/orca-release.json` keeps both hosts on the same version. The repository manages one thing in Orca's settings: the launch variables that load Orca's bundled skills in the Claude Code agents Orca starts, and in no other session. Every other setting is left to the app.
  - **T3 Code** (`packages/t3code.nix`), the desktop app from the upstream GitHub release on both platforms: the AppImage on NixOS and the signed app bundle on macOS, pinned in the KDE taskbar and the macOS Dock. On NixOS it starts at login, and `MS-7D91` [logs in by itself after a reboot](docs/install.md#unattended-login), so it stays reachable remotely. The official build carries T3's cloud configuration, so T3 Connect works; the nixpkgs build ships without it. `packages/t3code-release.json` pins one version for both hosts, and the scheduled dependency update refreshes it. Its settings are declared in `home/h82/t3code/settings.nix` and merged into `~/.t3/userdata/settings.json`, `client-settings.json`, and `desktop-settings.json` at each switch, so a rebuild also resets a preference changed in the app. The speech model, the microphone, and whether the host's server listens beyond itself come from `my.t3code` in each host file. The speech models and the audio runtime the app would otherwise download from its own Settings page are store paths placed under `~/.t3/userdata/speech`, so no download button is involved: the catalog is `packages/t3code-speech-release.json`, refreshed by `nix run .#t3code-speech-catalog` when the version moves. `keybindings.json` is left alone: the file here holds the app's 95 default bindings unchanged, so declaring it would freeze today's defaults.
  - **pi** (`home/h82/agents/pi.nix`) from the `pi` flake input. Synthetic is a declared provider in `~/.pi/agent/models.json`, and its models come from a snapshot of Synthetic's public catalog refreshed every 30 minutes (`home/h82/agents/synthetic-catalog.json`), without the `syn:*` and `infinite:*` alias rows. A switch replaces the whole provider, so a model gone from the snapshot leaves `models.json`. Each switch replaces `~/.pi/agent/auth.json` whole with a read-only file with two entries, `synthetic` and pi's built-in `opencode-go` provider. Each entry runs a command that reads the published `synthetic_api_key` or `opencode_go_api_key`, so a credential saved with `/login` does not survive a switch.
  - **Shared plugins, skills, and tools**: Claude Code, Codex, and pi use the same pinned revision of [pstack](https://github.com/cursor/plugins/tree/main/harness/pstack). Claude Code installs upstream’s own plugin. Upstream has no Codex or Pi version, so the [pstack module](home/h82/agents/pstack/default.nix) derives both from the Claude Code tree and adds an adapter, a model sheet, and the subagent files Pi needs. Pstack skills run only when you type them: `/pstack:poteto-mode` in Claude Code, `$pstack:poteto-mode` in Codex, and `/skill:poteto-mode` in Pi. All three harnesses list shared skills by domain. For example, `web-lenses` includes React performance and composition, and `project-skills` reads guidance from installed dependencies with TanStack Intent. Nix pins and installs shared guides on both machines. `fff-mcp`, `firecrawl-local`, `intent`, and `tokscale` are on `PATH`. Claude Code, Codex, and pi declare the same ten MCP servers (`fff`, `simlock`, `dart`, `decide`, Firecrawl Local's scraper, the read-only Deft design-skill search, ElevenLabs over OAuth, JPI Brain over OAuth, Exa web search, and Context7 documentation lookup), and Codex and pi also declare Figma's remote server; pi signs in with a client registered once for it because Figma refuses the registration pi would make for itself: [agent MCP servers](docs/agent-mcp.md). The pinned standalone skill registry also installs the public ElevenLabs skills in all three harnesses and Anthropic’s `claude-api` skill in Codex and pi, because Claude Code bundles its own. [Community skills](docs/community-skills.md). [Official skill references](docs/official-skills.md)
- **Toolchains and SDKs**: stable Flutter with bundled Dart and DevTools (`home/h82/dev/flutter.nix`), `.NET` 8 and 10 SDKs (`home/h82/dev/dotnet.nix`), Rust via `rustup` (on NixOS, `mise` leaves Rust to it, so pin a version in `rust-toolchain.toml` rather than `mise.toml`), with the pinned stable release (`packages/rust-release.json`) as the default toolchain and `rust-analyzer`, `rust-src`, and the Android and `wasm32-unknown-unknown` targets added to every installed toolchain at each switch, along with the iOS targets on macOS (`home/h82/dev/rust.nix`), Clang/LLVM, CMake, Ninja, and `vcpkg`, plus the OpenSSL libraries and headers through `pkg-config` (`home/h82/dev/cpp.nix`), Bun (`packages/bun.nix`), Swift (`swiftformat` and `swiftlint`, plus Xcode via `xcodes` on macOS), VSCodium (`home/h82/dev/vscodium.nix`), the pinned Android SDK (`packages/android-sdk.nix`), and `cargo-ndk` for Android builds of Rust crates (`home/h82/dev/android.nix`).
- **Device leases**: [simlock](docs/simlock.md) runs as a login service on both hosts and leases iOS Simulators (macOS) and Android Emulators to coding agents and T3 Code.
- **Decisions**: [decide](docs/decide.md) provides a human CLI and private IPC service for typed judgments, using MLX on macOS, CUDA on NVIDIA NixOS, and OpenRouter elsewhere.
- **Containers and Kubernetes**:
  - **NixOS (`MS-7D91`)**: the rootful Docker Engine with Compose and Buildx (`modules/nixos/services/docker.nix`) and a `minikube` service on it (`modules/nixos/services/minikube.nix`), plus `kubectl`, `kubernetes-helm`, `k9s`, and `minikube`.
  - **macOS (`MacBook-Pro-Mac17-9`)**: the Docker Engine in a Colima VM with Compose and Buildx (`home/h82/dev/containers.nix`), with `kubectl`, `kubernetes-helm`, and `minikube` as clients only (no automatic `minikube` cluster).

## Installation and operation

- [Fresh installation (NixOS)](docs/install.md): back up, verify disk IDs, partition with `disko`, install `MS-7D91-bootstrap`, recover the age identity, enroll Secure Boot and TPM2, and switch to `MS-7D91`.
- [macOS hosts](docs/macos.md): back up, reinstall macOS, install Nix, apply `MacBook-Pro-Mac17-9-bootstrap`, recover the user age identity, and switch to `MacBook-Pro-Mac17-9`.
- [Updates and recovery](docs/recovery.md): routine switches, rollbacks, LUKS and Secure Boot backup/repair from installation media, YubiKey replacement, desktop SSH key recovery/rotation, host decommission, and iPhone/iPad IPSW restore.
- [Adding a host](docs/adding-a-host.md): create a NixOS or macOS host directory, its bootstrap age material, per-host secrets, and `.sops.yaml` rules.
- [Flutter development](docs/flutter.md): terminal workflows, target builds, DevTools and managed SDK updates.
- [Android XR development](docs/android-xr.md): Android Studio Canary, the XR headset emulator image, and Galaxy XR over `adb`.
- [Shell configuration](docs/shell.md): Prezto parity, automatic updates, and migration of existing startup files.
- [Secret file conventions](secrets/README.md): sops/age layout, recipient rules, and recovery pipelines.

Each `<host>-bootstrap` output can be evaluated, built, and installed without private keys or tokens. Production `<host>` outputs also evaluate and build without plaintext secrets; activating them requires the host's recovered age identity and the encrypted files in `secrets/`.

## Development checks and CI

```sh
nix fmt -- --ci
nix flake check
nix build --no-link .#vmChecks.all  # NixOS VM tests; requires Linux with /dev/kvm
nix eval .#nixosConfigurations --apply builtins.attrNames
for host in $(nix eval --raw .#nixosConfigurations --apply 'c: toString (builtins.attrNames c)'); do
  nix build --no-link ".#nixosConfigurations.$host.config.system.build.toplevel"
done
nix eval .#darwinConfigurations --apply builtins.attrNames
for host in $(nix eval --raw .#darwinConfigurations --apply 'c: toString (builtins.attrNames c)'); do
  nix build --no-link ".#darwinConfigurations.$host.system"  # macOS builder only
done
```

### Continuous integration (`.github/workflows/check.yml`)

Every pull request runs `./scripts/agent-check` on its committed change range and `nix fmt -- --ci`. Enable the commit hooks with `git config core.hooksPath .githooks`. The Actions workflow does not build host configurations or run NixOS VM tests. Run those locally when needed.

### Scheduled maintenance (`.github/workflows/update-dependencies.yml`)

One workflow runs dependency updates and the Synthetic catalog refresh every 30 minutes, at :07 and :37. Manual dispatch selects `all` (the default), `dependencies`, or `catalogs`.

Catalog changes publish first, followed by dependency changes through the same direct push helper. Neither part waits for the full verification gate, so a scheduled run publishes in minutes. A failure in one part does not stop the other selected parts. Each candidate rebases onto changed `main` before its push.

The separate `verify-main` job checks out the published `main` and runs formatting and tooling checks. When a check fails, it opens or updates the `chore(deps): main verification failed` issue. Verification never blocks publication, and the workflow has no reconciliation PR path.

This workflow replaces `model-catalogs.yml` and `synthetic-models.yml`; external dispatch callers should use the new selection input. The merged `update-dependencies-reconcile` check owns updater, direct-publication, post-publication verification and issue-reporting, and selection coverage, including guard-removal mutations.

A coding agent runs installation, disk partitioning, key enrollment, or a host switch only when the owner instructs it to in the current session, for the host and steps named; see [Fresh installation](docs/install.md). Never run `disko`, `nixos-install`, `nixos-rebuild switch`, or `nr switch` on a host as a validation step.
