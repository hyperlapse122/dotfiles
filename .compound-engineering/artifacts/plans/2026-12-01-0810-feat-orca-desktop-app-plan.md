---
title: Orca Desktop App - Plan
type: feat
date: 2026-12-01
topic: orca-desktop-app
artifact_contract: ce-unified-plan/v1
product_contract_source: ce-brainstorm
execution: code
---

# Orca Desktop App - Plan

## Goal Capsule

- **Objective:** After a rebuild, the owner can launch Orca (stablyai/orca, the AI coding-agent IDE) and run its bundled CLI on both the NixOS desktop and the Mac, at the same pinned version on both.
- **Means:** Package the official GitHub release binaries in this repository for each platform, with one pin and one bump script shared by both (KTD1, KTD2, KTD3).
- **Product authority:** The repository owner. The Product Contract wins on behavior; KTDs win on mechanism. Declarative management of Orca's in-app settings is not active scope.
- **Stop conditions:** Stop and report if a release stops shipping the `amd64` deb or the `arm64-mac.zip`, if the unmodified macOS bundle fails its signature check after copying, or if any step would need `darwin-rebuild switch` or `nixos-rebuild switch` (owner-only per `AGENTS.md`).
- **Execution profile:** One pull request. Packaging, config, and CI work; prefer build and installCheck smoke proof over unit tests, except for the bump script, which gets unit tests.
- **Who finishes:** `ce-work` implements and verifies; the owner applies the change on each host.
- **Open blockers:** None.

---

## Product Contract

Product Contract preservation: changed: R4 — split into R4 (macOS `orca`) and R10 (Linux `orca-ide`), because NixOS Plasma 6 installs the GNOME Orca screen reader as `orca` by default (`services.orca.enable = mkDefault true` in nixpkgs `nixos/modules/services/desktop-managers/plasma6.nix`), and upstream names the Linux CLI `orca-ide` for that reason.

### Summary

Both hosts install Orca from its official GitHub release files, packaged in this repository as Nix packages. One pinned version covers Linux and macOS, and a bump script wired into the existing scheduled update flow moves it forward. Each host gets the CLI under the name upstream gives it on that platform.

### Problem Frame

The owner is moving back to Orca after retiring T3 Code. Orca ships almost daily (v1.4.284 and v1.4.285 were one day apart) and is not installed declaratively on either host today. The flake packaged Orca once before, as an AppImage in a bubblewrap sandbox, and retired it; that sandbox broke the host's rootless Podman. The obvious off-the-shelf routes do not fit either. The Home Manager module first proposed (evanriley/orca) packages an unrelated Zig and GTK music player of the same name, supports only `x86_64-linux`, and builds from source. On macOS, the Homebrew core `orca` cask is plotly's chart renderer, and stablyai's own tap pins a stale cask version (1.3.24).

### Key Decisions

- **Use stablyai/orca, not the evanriley/orca Home Manager module.** The proposed module installs a different program and cannot cover macOS. (session-settled: user-directed — chosen over adopting the evanriley/orca module and its music player: it is a different application that supports only x86_64-linux.) Governs R1, R2.
- **Both platforms download the GitHub release; Homebrew is not used for Orca.** (session-settled: user-directed — chosen over a stablyai/orca tap Homebrew cask on macOS: the owner wants one source of binaries for both platforms.) Governs R1, R2.
- **The repository owns updates on both platforms; the in-app updater does not.** A single pin keeps both hosts on one version. (session-settled: user-approved — chosen over leaving macOS to Orca's in-app updater: that path requires an install outside Nix and lets the hosts drift apart.) Governs R5, R6, R7, R8. Conflict call-out: on macOS, Home Manager copies app bundles writable, and Orca's only off switch for update checks is its own settings file, which this work does not manage. KTD6 records the residual.
- **This work installs the app and CLI only.** In-app settings stay owned by the app. (session-settled: user-directed — chosen over managing Orca settings declaratively and over adding login autostart: settings management is deferred to later work.)
- **CLI names follow upstream per platform.** Linux uses `orca-ide` and macOS uses `orca`, so the NixOS desktop keeps the screen reader's `orca` command. Governs R4, R10.

### Requirements

**Installation**

- R1. The NixOS desktop (`x86_64-linux`) installs Orca from the official stablyai/orca GitHub release Linux binary, packaged as a Nix package in this repository.
- R2. The Mac (`aarch64-darwin`) installs Orca from the official stablyai/orca GitHub release macOS archive, packaged as a Nix package in this repository.
- R3. On the Mac, Orca opens from Spotlight and the Dock like any other installed app, and the release's code signature stays intact.
- R4. On the Mac, the bundled `orca` CLI is on `PATH`.
- R10. On the NixOS desktop, the bundled CLI is on `PATH` as `orca-ide`, and this work adds no `orca` command there.

**Versioning and updates**

- R5. One pinned Orca version, with a verified hash for each platform's release file, governs both hosts.
- R6. A bump script moves the pin to the latest stable stablyai/orca release for both platforms at once.
- R7. The scheduled dependency update flow runs the bump script, and a failed refresh keeps the current pin, as the other release-pinned packages do.
- R8. Orca's in-app updater does not replace the installed app on either host.

**Repository rules**

- R9. Package selection branches on platform traits, never host names, and the macOS app parity check accounts for Orca.
- R11. Repository documentation stops listing Orca as a retired tool; T3 Code stays retired.

### Acceptance Examples

- AE1. **Covers R5, R6.** **Given** both hosts run Orca 1.4.285, **when** stablyai publishes 1.4.286 and the bump script runs, **then** the pin records 1.4.286 with new hashes for both the Linux and macOS files, and the next rebuild of either host installs 1.4.286.
- AE2. **Covers R7.** **Given** a new release whose macOS file is missing or has no digest yet, **when** the scheduled update runs, **then** the pin stays at the previous version for both platforms and the run reports the skipped update.
- AE3. **Covers R8.** **Given** Orca finds a newer release, **when** the owner leaves it alone, **then** the installed app is unchanged until a bump lands and the host is rebuilt.

### Scope Boundaries

- Declarative management of Orca settings (`~/.orca` and Electron user data) is deferred to later work.
- Login autostart on either host is out of scope.
- Hosts and architectures beyond the current two (`x86_64-linux`, `aarch64-darwin`) are out of scope.
- Orca's release-candidate channel (`orca@rc`), the headless `orca-server` tarballs, and the Android app are out of scope.
- Removing T3 Code data or a manually installed T3 Code from the hosts is out of scope; the repository already carries no T3 Code declarations, and retirement keeps user data.
- Considered and not built: putting the deb's computer-use helpers (`python3-gi`, `xdotool`, `xclip`, `xvfb`) on Orca's `PATH`. They serve X11 desktop automation, the desktop runs KDE on Wayland, and core IDE use does not need them; add them if a used feature reports a missing tool.
- Considered and not built: a Dock pin for Orca. Nobody asked for one, and `tests/darwin-config.nix` asserts the exact Dock order.

#### Deferred to Follow-Up Work

- Setting Orca's `automaticUpdateMode` to `off` through managed settings, once settings management is planned (closes the KTD6 residual).

### Dependencies / Assumptions

- stablyai/orca keeps publishing `orca-ide_<ver>_amd64.deb` and `Orca-<ver>-arm64-mac.zip` on each GitHub release, with a GitHub `digest` field on each asset (true for v1.4.285).
- The macOS release zip is signed and notarized, and an unmodified bundle copied into the Nix store keeps a valid signature (the retired T3 Code package relied on the same property).
- Daily releases mean frequent update PRs. The owner accepts that cadence.

### Sources / Research

- stablyai/orca releases: <https://github.com/stablyai/orca/releases>. The v1.4.285 deb carries `opt/Orca/orca-ide` (Electron), `opt/Orca/resources/bin/orca-ide` (bash CLI shim that resolves the app relative to its symlink target), `opt/Orca/resources/package-type` (`deb`), `usr/share/applications/orca-ide.desktop`, and icons.
- stablyai/orca `Casks/orca.rb`: macOS CLI path `Orca.app/Contents/Resources/bin/orca`, bundle id `com.stablyai.orca`.
- stablyai/orca updater source: `src/main/updater/linux-package/linux-update-package-type.ts` (`isExternallyManagedLinuxInstall` treats a deb marker without `/var/lib/dpkg/info/orca-ide.list` as externally managed), `src/shared/updater/automatic-update-mode.ts` (modes `off`, `notify`, `auto`; default `notify`), `src/main/updater/lifecycle/updater-status.ts`.
- evanriley/orca `docs/install.md`: confirms that project is an unrelated music player.
- Learnings: `.compound-engineering/artifacts/solutions/integration-issues/orca-sandbox-pause-process-poisons-host-rootless-podman.md`, `.compound-engineering/artifacts/solutions/integration-issues/orca-rejects-hardlinked-nix-store-skill-files.md`, `.compound-engineering/artifacts/solutions/integration-issues/autopatchelf-corrupts-static-pie-binaries-in-deb-packages.md`.
- Retired T3 Code package as the closest template: `git show 25e5842^:packages/t3code.nix`, `git show 25e5842^:scripts/t3code-release`, `git show 25e5842^:tests/test_t3code_release.py`, and `git show 25e5842` for every touch point.

---

## Planning Contract

### Key Technical Decisions

- KTD1. **Build Linux from the deb with explicit autoPatchelf, not the AppImage.** The deb route matches `packages/claude-desktop.nix`, avoids the bubblewrap sandbox that broke rootless Podman, and keeps the `package-type` marker that makes Orca treat a dpkg-less install as externally managed. Instantiates the "Both platforms download the GitHub release" Key Decision for R1. (session-settled: user-directed — chosen over a stablyai/orca tap Homebrew cask on macOS: the owner wants one source of binaries for both platforms.)
- KTD2. **Copy the signed `Orca.app` unmodified into `$out/Applications` with fixup skipped.** Home Manager `copyApps` already surfaces `home.packages` apps in `~/Applications/Home Manager Apps`, which Spotlight indexes and VSCodium uses today (`docs/macos.md`). Governs the mechanism for R2, R3.
- KTD3. **One pin file `packages/orca-release.json` keyed by system, refreshed by `scripts/orca-release`.** Shape `{version, platforms.{x86_64-linux,aarch64-darwin}.{asset,sha256,hash}}` as in `packages/opencode-release.json`. The script follows `scripts/opencode-release`: skip drafts and prereleases, require exactly one matching asset and a GitHub `digest` per system, write only when every system resolved and the version is strictly newer, exit non-zero on failure. Governs the mechanism for R5, R6.
- KTD4. **The workflow refresh soft-fails and restores the pin.** Mirror the opencode step in `.github/workflows/update-dependencies.yml`: on failure, warn and `git checkout` the pin; on change, `commit_if_pin_changed orca`. Governs the mechanism for R7.
- KTD5. **Expose the CLI as a symlink to the bundled shim, under the platform's upstream name.** Linux links `bin/orca-ide` to `opt/Orca/resources/bin/orca-ide`; macOS links `bin/orca` to `Applications/Orca.app/Contents/Resources/bin/orca`. The shims resolve the app through their symlink target, which the deb's own postinst relies on. Governs the mechanism for R4, R10.
- KTD6. **Updater: rely on Orca's own detection on Linux; accept the default `notify` mode on macOS.** Linux needs nothing extra, because the deb marker without a dpkg file list makes Orca refuse to self-install. On macOS, Orca checks and notifies but never downloads in `notify` mode; if the owner clicks install, the next apply's `copyApps` sync restores the pinned bundle. The strict reading of R8 needs `automaticUpdateMode: off` in Orca's settings, which the settled install-only scope excludes; this residual is recorded, not built. Instantiates the "repository owns updates" Key Decision for R8. (session-settled: user-approved — chosen over leaving macOS to Orca's in-app updater: that path requires an install outside Nix and lets the hosts drift apart.)
- KTD7. **Leave cross-host binaries unpatched.** `opt/Orca/resources/orcad-template/targets/*` holds binaries Orca copies to remote hosts, including darwin and Windows builds; patching them would bind them to this host's store. Patch only the Linux ELF files the local app runs, using the learning's pattern (`dontAutoPatchelf`, explicit `autoPatchelf` over chosen paths, restore any static-pie file). Governs the mechanism for R1.
- KTD8. **pname `orca-ide` on both platforms, one Home Manager module outside `home/h82/desktop/`.** A shared pname distinct from nixpkgs' `orca` keeps the macOS parity check satisfied without a `darwin-apps.nix` entry (`tests/darwin-config.nix` only requires entries for NixOS-only pnames) and avoids confusion with the screen reader. The module lives at `home/h82/orca.nix`, because `home/h82/desktop/` is imported only on NixOS. Governs R9.

### High-Level Technical Design

The pin is the one source both platform builds and the update flow share.

```mermaid
flowchart TB
  GH[GitHub release vX.Y.Z<br/>deb + arm64-mac.zip + digests] --> REL[scripts/orca-release]
  REL -->|writes only when both systems resolve| PIN[packages/orca-release.json]
  WF[update-dependencies.yml] -->|runs, restores pin on failure| REL
  PIN --> PKG[packages/orca.nix]
  PKG -->|x86_64-linux: deb + autoPatchelf + wrapper| LNX[orca-ide app + bin/orca-ide]
  PKG -->|aarch64-darwin: unmodified Orca.app| MAC[Applications/Orca.app + bin/orca]
  LNX --> HM[home/h82/orca.nix home.packages]
  MAC --> HM
  HM -->|NixOS| DESK[desktop entry + PATH]
  HM -->|macOS copyApps| APPS[~/Applications/Home Manager Apps]
```

### Assumptions

- Home Manager `copyApps` resyncs a changed bundle back to the store copy on apply. The dossier read this from a local store copy of Home Manager, not the locked revision; U4 verification confirms it on the Mac.
- The Electron runtime library list from `packages/claude-desktop.nix` covers Orca's Electron build; autoPatchelf reports any missing library at build time.

---

## Implementation Units

### U1. Release pin and bump script

**Goal:** A shared pin and a script that refreshes it for both systems.

**Requirements:** R5, R6; KTD3.

**Dependencies:** None.

**Files:**

- Create: `scripts/orca-release`, `packages/orca-release.json`, `tests/test_orca_release.py`
- Modify: `packages/agent-tools.nix`, `packages/default.nix`, `tests/python-script-checks.nix`

**Approach:**

1. Write `scripts/orca-release` from `scripts/opencode-release`, with target assets `orca-ide_<ver>_amd64.deb` for `x86_64-linux` and `Orca-<ver>-arm64-mac.zip` for `aarch64-darwin`, and the shared helpers in `scripts/release_pin.py`.
2. Seed `packages/orca-release.json` at v1.4.285 from the release digests.
3. Register `orcaRelease` through `releaseHelper` in `packages/agent-tools.nix` and expose `orca-release` in the Linux block of `packages/default.nix`, where the other release apps live.
4. Add `tests/test_orca_release.py` modeled on `tests/test_opencode_release.py` and wire it in `tests/python-script-checks.nix`.

**Patterns to follow:** `scripts/opencode-release`, `tests/test_opencode_release.py`, `git show 25e5842^:scripts/t3code-release` for the deb-plus-zip asset pair.

**Test scenarios:**

- Covers AE1. A newer stable release with both assets and digests writes the new version and both SRI hashes.
- A release equal to the pinned version leaves the file byte-identical.
- Covers AE2. A release missing the macOS zip exits non-zero and leaves the pin unchanged.
- A release whose asset has no `digest` exits non-zero and leaves the pin unchanged.
- Drafts and prereleases (including the `android-v*` tags) are skipped in favor of the newest stable `v*` release.
- Two assets matching one system's pattern exit non-zero.

**Verification:** The script's unit check passes, and the seeded pin hashes match the v1.4.285 asset digests.

### U2. Linux package

**Goal:** `orca-ide` builds from the pinned deb, launches, and exposes its CLI and desktop entry.

**Requirements:** R1, R10, R8; KTD1, KTD5, KTD6, KTD7, KTD8.

**Dependencies:** U1.

**Files:**

- Create: `packages/orca.nix`
- Modify: `tests/desktop-packages.nix` (or the Linux check table it belongs to), `tests/linux-checks.nix` if a new check needs registering

**Approach:**

1. Read the pin, select the platform entry, and throw for an unpinned system, as `packages/opencode.nix` does.
2. Unpack the deb, install `opt/Orca` under `$out/opt/Orca` and `usr/share` under `$out/share`, and point the desktop entry's `Exec` at the wrapped binary.
3. Patch only the local Linux ELF files per KTD7, with the Electron libraries and runpaths from `packages/claude-desktop.nix`.
4. Wrap `opt/Orca/orca-ide` with the claude-desktop wrapper flags (`XDG_DATA_DIRS`, `xdg-utils` on `PATH`, the Wayland ozone hint).
5. Link `bin/orca-ide` to the bundled shim per KTD5, and keep `resources/package-type` intact per KTD6.

**Execution note:** This is packaging; prove it with installCheck smoke runs rather than unit tests.

**Patterns to follow:** `packages/claude-desktop.nix`, `.compound-engineering/artifacts/solutions/integration-issues/autopatchelf-corrupts-static-pie-binaries-in-deb-packages.md`.

**Test scenarios:**

- installCheck runs each patched local helper (`orca-sidecar`, `orca-provider-exec`, `journal-file-lock`, `orca-wayland-clipboard`) far enough to prove it loads, not just that it exists.
- installCheck confirms `orcad-template/targets` files are byte-identical to the deb.
- installCheck confirms `resources/package-type` still reads `deb`.
- The Linux package check asserts pname `orca-ide`, executable `orca-ide`, desktop entry `orca-ide.desktop`, and the absence of `bin/orca` in the package.

**Verification:** The x86_64-linux package and its checks build in CI; the desktop entry and CLI resolve to the store path.

### U3. macOS package

**Goal:** The same `packages/orca.nix` builds an unmodified, signed `Orca.app` plus the `orca` CLI on `aarch64-darwin`.

**Requirements:** R2, R3, R4; KTD2, KTD5, KTD8.

**Dependencies:** U1, U2.

**Files:**

- Modify: `packages/orca.nix`, `tests/darwin-outputs.nix`

**Approach:**

1. On darwin, unzip the pinned archive, copy `Orca.app` into `$out/Applications` with fixup skipped.
2. Link `bin/orca` to the bundle's `Contents/Resources/bin/orca` per KTD5.
3. Keep the bundle name in one place that the package and the test both read, as the retired T3 Code package did.

**Patterns to follow:** `git show 25e5842^:packages/t3code.nix` (darwin branch), `git show 25e5842 -- tests/darwin-outputs.nix`.

**Test scenarios:**

- The darwin output check compares the bundle's main executable byte-for-byte with the release zip and fails with a broken-signature message on mismatch.
- The check confirms `bin/orca` resolves into the bundle.

**Verification:** The darwin output checks build on the Mac, and `codesign --verify --deep --strict` passes on the built bundle.

### U4. Home Manager wiring

**Goal:** Both hosts install the package through one module that branches on platform, never host name.

**Requirements:** R9, R3, R4, R10; KTD8.

**Dependencies:** U2, U3.

**Files:**

- Create: `home/h82/orca.nix`
- Modify: `home/h82/default.nix`, `packages/default.nix` (unconditional block, so both systems expose `orca`)

**Approach:**

1. Add `home/h82/orca.nix` that puts the package in `home.packages`, imported from `home/h82/default.nix` for both kinds.
2. Expose the package attr in the unconditional block of `packages/default.nix`.
3. Leave `modules/shared/darwin-apps.nix` unchanged; the shared pname satisfies the parity check per KTD8.

**Patterns to follow:** how `home/h82/default.nix` imports cross-platform packages; `home/h82/agents/opencode.nix` for importing a package file directly.

**Test scenarios:**

- The macOS parity check (`tests/darwin-config.nix`) passes with Orca present on both platforms.
- The NixOS home closure includes `orca-ide` and no repository-added `orca` executable.

**Verification:** Both host configurations evaluate. On the Mac, after the owner applies, Orca opens from Spotlight from `~/Applications/Home Manager Apps`.

### U5. Scheduled update flow

**Goal:** The weekly update workflow refreshes the Orca pin and keeps it on failure.

**Requirements:** R7; KTD4.

**Dependencies:** U1.

**Files:**

- Modify: `.github/workflows/update-dependencies.yml`, `tests/update-dependencies-reconcile.sh`, `tests/update-workflow.py` if its policy enumerates pins

**Approach:**

1. Add an Orca refresh step after the opencode one that warns and restores the pin on failure.
2. Add `commit_if_pin_changed orca packages/orca-release.json`.
3. Teach the reconcile test's `nix` stub the `.#orca-release` call and update its expected per-pin commit count.

**Patterns to follow:** the opencode refresh and commit lines in `.github/workflows/update-dependencies.yml`.

**Test scenarios:**

- Covers AE2. When the stubbed `orca-release` fails, the workflow test sees the pin restored and no Orca commit.
- When the stub changes the pin, the test sees one `chore(packages): bump orca to <ver>` commit among the per-pin commits.

**Verification:** The workflow checks in `tests/workflow-checks.nix` pass.

### U6. Documentation

**Goal:** The docs describe Orca as managed again.

**Requirements:** R11.

**Dependencies:** U4, U5.

**Files:**

- Modify: `README.md`, `docs/macos.md`, `docs/repository-reference.md`

**Approach:**

1. Remove Orca from the retired-tools line in `README.md` and note it as managed again, as the line already does for Oh My Pi; T3 Code stays listed.
2. Add Orca beside VSCodium in the Nix-apps note in `docs/macos.md`.
3. Add `orca-release` to the release updaters in `docs/repository-reference.md`.

**Test expectation:** none -- documentation only; `./scripts/agent-check` covers markdown lint.

**Verification:** `./scripts/agent-check` passes.

---

## Verification Contract

| Gate | Command or check | Applies to |
| --- | --- | --- |
| Formatting and markdown lint | `nix develop .#agent-check -c ./scripts/agent-check` | All units |
| Release script unit tests | the `orca-release` check from `tests/python-script-checks.nix` | U1 |
| Linux package and checks | x86_64-linux checks in CI (the Mac cannot build x86_64-linux locally) | U2, U4 |
| Darwin outputs | darwin checks from `tests/darwin-checks.nix` on the Mac | U3, U4 |
| Workflow tests | checks from `tests/workflow-checks.nix` | U5 |
| Host evaluation | both host configurations evaluate without switching | U4 |

Never run `darwin-rebuild switch`, `nixos-rebuild switch`, or `nr switch`; the owner applies.

---

## Definition of Done

- Every unit's verification passes, with CI green for the Linux checks.
- `packages/orca-release.json` pins v1.4.285 or newer with digests that match the release.
- No `bin/orca` exists in the Linux package, and `bin/orca` resolves into the bundle on macOS.
- The KTD6 residual appears in the PR body.
- No abandoned-attempt code, such as an AppImage branch or a bwrap wrapper, remains in the diff.
