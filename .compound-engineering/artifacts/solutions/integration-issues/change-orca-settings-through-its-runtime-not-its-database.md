---
title: Change Orca's settings through its runtime, not its profile database
date: "2026-12-01"
category: integration-issues
module: Orca settings (Home Manager activation)
problem_type: best_practice
component: activation
severity: medium
applies_when:
  - "The flake needs to set or reapply a value in Orca's own settings, such as agent launch variables or automaticUpdateMode"
  - "An activation step would otherwise open ~/Library/Application Support/orca/profiles/*/profile-state.db or ~/.config/orca/profiles/*/profile-state.db"
  - "A value stored in an app-owned settings store names a path in the Nix store"
tags: ["orca", "profile-state", "sqlite", "runtime-client", "mutateagentlaunch", "agentdefaultenv", "home-manager", "activation", "stable-path"]
retire_when: "Orca ships a documented CLI command or settings file that sets agent launch variables and its other settings offline; check `orca --help` for a settings command"
---

# Change Orca's settings through its runtime, not its profile database

## Context

Orca keeps its settings as JSON inside a SQLite database (`profiles/<id>/profile-state.db`, table `profile_state_documents`, domain `settings`), so no file exists for Home Manager to own and `orca --help` (1.4.285) has no settings command. The first plan for loading Orca's bundled skills only in agents Orca launches (`.compound-engineering/artifacts/plans/2026-12-01-1733-feat-orca-launch-skills-plan.md`) wrote that row directly from an activation step and skipped the write while Orca was running. Review showed both halves were wrong:

- Orca's own offline writer takes a maintenance lock, checks an authority marker, and writes with a revision compare-and-swap that also bumps a profile-wide `revision` in `profile_state_meta`. A raw SQLite write bypasses all three, and the running app's next save can then fail its expected-revision check.
- Applies are normally run from an Orca terminal, so "skip while Orca runs" skipped almost every apply. A skipped write that had stored a Nix store path would later point at a garbage-collected path, and omp refuses to start when `PI_CONFIG_FILES` names a missing overlay.

## Guidance

Write Orca settings through the running app's runtime, the way Orca's own CLI does (in the Orca package, `out/cli/agents/agent-hooks.js` calls `client.call('settings.update', ...)` on a `RuntimeClient`).

- Load `app.asar.unpacked/out/cli/runtime/client.js` from the pinned package and run it in Orca's own Electron with `ELECTRON_RUN_AS_NODE=1`, as `Resources/bin/orca` does. `packages/orca-agent-skills-helper.nix` does this, using the unwrapped binary on Linux because the launcher wrapper adds GUI flags.
- Construct the client with `new RuntimeClient(undefined, timeout, null, null)`. The two nulls pin it to this machine's runtime, because the default constructor reads `ORCA_PAIRING_CODE` and `ORCA_ENVIRONMENT` and can select a remote Orca (`scripts/orca-agent-skills.js`).
- Check `getOfflineRuntimeAdmission().reachable` first. When Orca is closed, change nothing and say so.
- For per-agent launch variables, call `settings.mutateAgentLaunch` with `{ type: 'environment-set', agent, name, value }` (or `environment-remove`). It changes one variable and leaves the agent's other variables and arguments alone. It needs the `settings-write` permission, which local owner clients hold. `settings.getAgentLaunch` returns variable names only (`environmentNames`), never values, so a helper cannot compare before writing.
- Store only paths that survive a pin bump. `home/h82/orca.nix` links the store tree at `~/.local/share/orca-agent-skills` and stores that path, so a write is needed once, not per generation.

## Why This Matters

Orca owns the database and its integrity protocol, so any outside writer has to re-implement a lock, a marker check, and two revision counters that can change between releases. The runtime method lets Orca validate, persist, and broadcast the change itself, works in the common case where Orca is open, and fails with an error instead of a silently diverged store.

## When to Apply

Whenever the flake changes any Orca setting, including the deferred `automaticUpdateMode` management. Check the pinned package for a matching runtime method first (`grep` the `out/main` chunks for `settings.` method names such as `settings.update` and `settings.mutateAgentLaunch`). When only `settings.update` fits, read the current value with `settings.get` and merge, because it replaces whole top-level keys.

## Examples

Probe the runtime without changing anything (macOS paths, Orca 1.4.285):

```bash
A="$HOME/Applications/Home Manager Apps/Orca.app/Contents"
ELECTRON_RUN_AS_NODE=1 "$A/MacOS/Orca" -e '
  const { RuntimeClient } = require(process.argv[1] + "/cli/runtime/client.js");
  (async () => {
    const c = new RuntimeClient(undefined, 60000, null, null);
    if (!(await c.getOfflineRuntimeAdmission()).reachable) return console.log("unreachable");
    const r = await c.call("settings.getAgentLaunch", undefined, { timeoutMs: 10000 });
    console.log(r.result.settings.environmentNames);
  })();
' "$A/Resources/app.asar.unpacked/out"
```

Two other facts from the same work, which the code does not show:

- The installed skill text matches `skills/<name>/SKILL.md` in Orca's repository at the release tag, and `resources/skills/current-manifest.json` there records its hashes, so `packages/orca-agent-skills.nix` fetches it from the tag. Reading it out of the app's main-process chunks broke in 1.4.287, when `bundled-skill-filesystem-*.js` was merged into `node-cli-*.js`, which requires modules that stay inside `app.asar`. `out/cli/skills/bundled-skill-guides.js` holds the guides `orca skills get` prints, which hash differently.
- Orca 1.4.285 adds `--standalone` to every OpenCode 2 launch, so a per-launch `OPENCODE_CONFIG_CONTENT` never reaches a background service that other OpenCode clients share.

Related: [Orca rejects skill files hardlinked by the Nix store optimiser](orca-rejects-hardlinked-nix-store-skill-files.md) covers the earlier global install that this per-launch delivery replaces.
