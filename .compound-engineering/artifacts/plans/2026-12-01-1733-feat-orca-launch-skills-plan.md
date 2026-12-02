---
title: Orca Launch Skills - Plan
type: feat
date: 2026-12-01
topic: orca-launch-skills
artifact_contract: ce-unified-plan/v1
product_contract_source: ce-brainstorm
execution: code
---

# Orca Launch Skills - Plan

## Goal Capsule

- **Objective:** Claude Code, OpenCode, and omp sessions that Orca launches as agents can use Orca's bundled skills, and sessions started any other way never see them.
- **Means:** The flake builds the skill set from the pinned Orca package into a tree linked at a stable path outside every harness skill root (KTD1, KTD2). An activation helper asks the running Orca, through Orca's own runtime client, to set one environment variable per agent in its agent launch settings, and that variable points the harness at the tree (KTD3, KTD4).
- **Product authority:** The repository owner. The Product Contract wins on behavior, and the KTDs win on mechanism.
- **Stop conditions:** Stop and report in any of these cases:
  - For some harness, no Orca setting can deliver the skills to both the terminal and the chat launch (R3).
  - Neither the default OpenCode launch nor the KTD3 `--standalone` fallback keeps the skills to Orca-launched OpenCode sessions (R2, KTD3).
  - The pinned package's bundled skill texts stop matching its manifest hashes (KTD1).
  - The pinned package's runtime client no longer offers `settings.mutateAgentLaunch` with `environment-set` (KTD4).
  - A step would need `darwin-rebuild switch`, `nixos-rebuild switch`, or `nr switch`. Those are owner-only per `AGENTS.md`.
- **Execution profile:** One pull request. Packaging, a Node helper with tests, activation wiring, flake checks, and docs.
- **Who finishes:** `ce-work` implements and verifies. The owner applies the change on each host, with Orca open or with the helper run once after Orca starts, and confirms AE1 and AE2 in a live Orca session.
- **Open blockers:** None.

---

## Product Contract

Product Contract preservation: unchanged in meaning. The three Deferred to Planning questions are resolved in place by KTD1 to KTD5 and removed from Outstanding Questions. The Scope Boundaries considered-and-not-built lines and the Dependencies / Assumptions describe the mechanism planning chose.

### Summary

The flake ships the full skill set bundled with the pinned Orca release and points Orca's per-agent launch settings at it. When Orca starts Claude Code, OpenCode, or omp, the skills load, on both hosts. A session started from a plain shell, another orchestrator, or a different app does not get them, and the version moves with the Orca pin.

### Problem Frame

Agents that Orca launches do not know Orca's bundled skills (`orca-cli`, `orchestration`, and the rest), so they cannot drive Orca's CLI or its orchestration flow. The flake used to install these skills into the global harness skill roots. That was removed on 2026-10-04 because the skills reached sessions started by other orchestrators (`.compound-engineering/artifacts/solutions/integration-issues/orca-rejects-hardlinked-nix-store-skill-files.md`). The owner wants the skills back for Orca-launched agents without bringing that leak back.

### Key Decisions

- **Only agents that Orca launches get the skills.** A harness the owner types into an Orca terminal by hand is not covered. Sub-agents of an Orca-launched session are covered where the harness's injection path is inherited. (session-settled: user-directed — chosen over every run inside Orca, including hand-typed harnesses, and over top-level sessions only: the owner wants the scope tied to Orca's agent launch.) Governs R1, R2, R3.
- **Load the whole bundle and follow it as it changes.** (session-settled: user-approved — chosen over the 11 manifest skills without `agent-browser` and over a hand-picked allowlist: following the bundle avoids a separate list to maintain.) Governs R4, R5.
- **Reach the harnesses through Orca's settings and leave global harness configuration alone.** The flake may still place the skill files, as long as they stay outside every harness skill root. (session-settled: user-approved — chosen over taking the skill content from the installed app at launch, for example with `orca skills get`: a separate copy is simpler and still leaves the global roots untouched.) Governs R6, R7, R8.
- **Orca skills are an exception to the shared-skill rules.** `docs/contributing.md` says each shared skill reaches every harness exactly once through its skill root, and that outside skills enter through `community-skills.json`. These skills are scoped to Orca launches, and the Orca pin is their source, so they follow neither rule and the docs record the exception. Governs R9.

### Requirements

**Scope of loading**

- R1. When Orca launches Claude Code, OpenCode, or omp as an agent, Orca's bundled skills are available in that session.
- R2. A session that Orca did not launch does not see these skills. That covers a plain shell, another orchestrator, an IDE, and a harness the owner types into an Orca terminal by hand.
- R3. Both of Orca's agent surfaces load the skills: the terminal (TUI) launch and the native chat launch.

**Skill set and version**

- R4. The loaded set is everything the pinned Orca release bundles, meaning every skill in its manifest plus `agent-browser`.
- R5. The skills match the pinned Orca version. When the Orca pin moves, the next rebuild picks up added, changed, and removed skills with no separate list or pin to update.

**Configuration surface**

- R6. Nothing is added to or changed in `~/.claude/skills`, `~/.config/opencode/skills`, `~/.omp/agent/skills`, `~/.agents/skills`, or any other global harness configuration.
- R7. The flake manages only the Orca settings keys this injection needs. It preserves every other Orca setting, including the owner's own values in those same per-agent settings that are unrelated to skill loading.
- R8. Each apply restores the skill injection in Orca's settings if it was removed or changed, which matches the repository's rule that managed settings win over local changes.

**Repository rules**

- R9. The repository docs record that Orca skills are scoped to Orca launches and sit outside the shared-skill and community-registry rules, and why.
- R10. The behavior is the same on the NixOS desktop and the Mac, and module logic branches on traits or platform, never host names.

### Acceptance Examples

- AE1. **Covers R1, R3.** **Given** a rebuilt host, **when** the owner starts a Claude Code agent from Orca, in either the terminal or the chat surface, **then** the session lists `orca-cli` and `orchestration` among its skills.
- AE2. **Covers R2, R6.** **Given** the same host, **when** the owner runs `claude`, `opencode`, or `omp` from a terminal outside Orca, or types it into an Orca terminal by hand, **then** no Orca bundled skill is listed, and the global skill roots hold only the skills they held before.
- AE3. **Covers R5.** **Given** the Orca pin moves to a release that adds or drops a bundled skill, **when** the host is rebuilt, **then** Orca-launched agents see the new set and no stale skill remains.
- AE4. **Covers R7, R8.** **Given** the owner added their own argument or environment variable for an agent in Orca's settings, **when** the host is applied again, **then** that value is still there next to the restored skill injection.

### Scope Boundaries

- Codex, Gemini, and other harnesses the flake does not manage are out of scope.
- Managing any other Orca setting, including `automaticUpdateMode`, stays deferred to the settings-management work named in `.compound-engineering/artifacts/plans/2026-12-01-0810-feat-orca-desktop-app-plan.md`.
- Making Orca's Skills screen or `orca skills installed` report these skills as installed is out of scope. Orca's own "install skills" action installs globally and is not used.
- Trimming the context cost of unused skills (for example the Jira and Linear skills) is out of scope; the whole bundle loads by decision.
- Orca's remote (SSH or `orca serve`) agent launches are out of scope.
- Considered and not built: writing Orca's `profile-state.db` directly. Orca guards its own writes with a maintenance lock, an authority marker, and revision compare-and-swap, and a raw SQLite write would bypass all three. KTD4 goes through Orca's runtime instead. An Orca CLI command that writes these settings offline would change this call.
- Considered and not built: a login agent that applies the settings when Orca starts. The value is a stable path (KTD2), so it stays valid once written. When Orca was closed during an apply, the notice and the on-PATH helper cover that apply (KTD5). Repeated reports of a missing injection would change this call.
- Considered and not built: an ownership ledger for removing variables the declaration drops. The three variable names are fixed and rewritten on every apply. The deferred retirement step can remove them by name.

#### Deferred to Follow-Up Work

- A one-shot retirement step that removes the managed environment entries if this feature is later retired, per the retirement rules in `docs/contributing.md`.

### Dependencies / Assumptions

- Orca 1.4.285 keeps its settings as JSON in `profile-state.db`, not in a file Home Manager can own, and its CLI has no settings command. Its runtime exposes `settings.getAgentLaunch` (variable names only, never values) and `settings.mutateAgentLaunch` with `environment-set` and `environment-remove` mutations, under the `settings-write` permission that local owner clients hold. Orca's CLI changes settings the same way (`out/cli/agents/agent-hooks.js` calls `settings.update` through `RuntimeClient`).
- The settings include `agentDefaultArgs` (agent id to an argument string) and `agentDefaultEnv` (agent id to an environment map). Terminal launches read both. Chat launches read `agentDefaultEnv` through Orca's agent launch environment resolver, and they read `agentDefaultArgs` only to pick a permission mode.
- Orca's own skill-status check rejects symlinked or hardlinked skill files. That check governs only Orca's Skills screen, which is out of scope, so the harnesses' loading behavior decides the file layout.

### Sources / Research

- `.compound-engineering/artifacts/solutions/integration-issues/orca-rejects-hardlinked-nix-store-skill-files.md`: the earlier global install, why it was removed, and Orca's link-count check, which 1.4.285 still has in `app.asar.unpacked/out/main/chunks/skill-package-identity-*.js`.
- `.compound-engineering/artifacts/plans/2026-12-01-0810-feat-orca-desktop-app-plan.md`: Orca packaging, the shared pin, and the deferred settings management.
- `packages/orca.nix`, `packages/orca-release.json`, `home/h82/orca.nix`: the current Orca pin and install on both hosts.
- `home/h82/agents/skills.nix`: the three managed harness skill roots.
- `docs/contributing.md`: the shared-skill and community-registry rules R9 makes the exception to.
- Installed Orca 1.4.285 (`Contents/Resources` on macOS):
  - `skills/current-manifest.json` lists `jira-tickets`, `linear-tickets`, `orca-cli`, `orca-computer-use`, `orca-emulator`, `orca-emulator-android`, `orca-jira`, `orca-linear`, `orca-per-workspace-env`, `orca-plugin-authoring`, and `orchestration`. Each package is a single `SKILL.md` with an `exactSha256`.
  - `skills/agent-browser/` ships beside the manifest.
  - `app.asar.unpacked/out/main/chunks/bundled-skill-filesystem-*.js` exports a `{name, text}` list whose texts hash to the manifest's `exactSha256` for all 11 skills. Plain Node loads this list without Electron.
  - `out/cli/skills/bundled-skill-guides.js` holds the CLI guides behind `orca skills get`. Their hashes differ from the manifest, so they are not the installed text.
- Orca launch environment handling in `app.asar`:
  - Orca appends its own plugin to an existing `CLAUDE_CODE_PLUGIN_DIRS` and keeps the value's other entries.
  - Orca layers model and agent choices into an existing `OPENCODE_CONFIG_CONTENT`.
  - Orca overrides `OPENCODE_CONFIG_DIR` with its own overlay, so this work must not use that variable.
  - The agent ids include `claude`, `claude-agent-teams` (which runs `orca claude-teams` and expects a `claude` process), `opencode`, `opencode2`, and `omp`.
  - Orca's bundled Node (`Contents/Helpers/Orca Agents.app` on macOS, or the Electron binary with `ELECTRON_RUN_AS_NODE=1`, as `Resources/bin/orca` chooses) loads `out/cli/runtime/client.js`. A read-only `settings.getAgentLaunch` call through it reached the running app on this Mac.
- Harness checks on this Mac:
  - Claude Code 2.1.333 has `--plugin-dir` and reads `CLAUDE_CODE_PLUGIN_DIRS`.
  - OpenCode 2.4.3 reads `skills.paths` from config and accepts `OPENCODE_CONFIG_CONTENT`.
  - omp 19.4.0 honors `PI_CONFIG_FILES` as a config overlay: `skills.customDirectories` resolved from an overlay file named by that variable.

---

## Planning Contract

### Key Technical Decisions

- KTD1. **Build the skill tree from the pinned Orca package, not from the source tag.** A Nix derivation takes the `packages/orca.nix` output, loads `bundled-skill-filesystem-*.js` with nixpkgs Node, and keeps the entries whose text matches each `current-manifest.json` `exactSha256`. It writes each match as `skills/<name>/SKILL.md` and copies `skills/agent-browser/` from the package. The build fails when the manifest names a skill with no matching text, or when the chunk or manifest is missing. The source tag lacks `agent-browser` and would need a second hash in the pin, while the package already carries both and is pinned. Governs the mechanism for R4, R5.
- KTD2. **One tree serves all three harnesses, reached through a stable path.** The tree holds `skills/`, a `.claude-plugin/plugin.json` that makes it a Claude Code plugin, and an omp overlay file that sets `skills.customDirectories` to the stable path's `skills/`. Home Manager links the store tree at `~/.local/share/orca-agent-skills`, outside every skill root. Every value Orca stores names that stable path, so a pin bump changes only the link target and the stored text stays the same across generations. The link-count check in Sources applies only to Orca's Skills screen, so a store-backed tree is fine for the harnesses. Governs the mechanism for R4, R5, R6.
- KTD3. **Inject through `agentDefaultEnv` only, one owned variable per agent.**
  - `claude` and `claude-agent-teams`: `CLAUDE_CODE_PLUGIN_DIRS`, the stable tree path.
  - `opencode` and `opencode2`: `OPENCODE_CONFIG_CONTENT`, a JSON value whose `skills.paths` names the stable `skills/` path.
  - `omp`: `PI_CONFIG_FILES`, the stable overlay path.

  Environment reaches both the terminal and chat launches, while `agentDefaultArgs` reaches chat only as a permission signal. Child processes inherit it, so sub-agents of an Orca-launched session see the skills, as the Key Decision allows. `OPENCODE_CONFIG_DIR` is avoided because Orca overrides it. If verification shows an Orca-launched OpenCode TUI joins a shared background service, the fallback is a `--standalone` argument for the OpenCode agents. The helper writes that argument through the same runtime method (KTD4), keeping the owner's other arguments in the string. Governs the mechanism for R1, R2, R3. (session-settled: user-approved — chosen over taking the skill content from the installed app at launch: a separate copy reached through Orca's settings leaves the global roots untouched.)
- KTD4. **A Node helper writes through Orca's own runtime client.** `scripts/orca-agent-skills.js` runs under the pinned Orca's bundled Node, picked the way `Resources/bin/orca` picks it. It loads `out/cli/runtime/client.js` from the pinned package and reads a JSON declaration of agent id to variable to value, plus any fallback argument token. When the runtime is reachable, it sends one `settings.mutateAgentLaunch` `environment-set` per declared variable. Orca then validates, persists, and broadcasts the change itself, and leaves every other variable, argument, and setting as it was (R7). A missing method or a rejected mutation exits non-zero. The helper never opens `profile-state.db`. Governs the mechanism for R7, R8.
- KTD5. **When Orca's runtime is unreachable, print a notice and change nothing.** This covers Orca being closed, or not yet run on this host. The stored values name the KTD2 stable path, so once a value is written it stays correct across pin bumps and generations. A closed-Orca apply misses only a value that was never written or that the owner removed. The notice says to run `orca-agent-skills` once Orca is open, and the helper stays on PATH for that. A skip is not an activation failure, while a malformed declaration fails loudly. Governs the mechanism for R8.
- KTD6. **Let Orca's runtime client resolve the user-data path.** `RuntimeClient` defaults to Orca's own per-platform user-data path, so the module needs no platform branch for it. Platform branching stays where the package resources live (U1) and where Orca's bundled Node lives (U2), both decided by `stdenv.hostPlatform.isDarwin`. Governs R10.

### High-Level Technical Design

```mermaid
flowchart TB
  PIN[packages/orca-release.json] --> PKG[packages/orca.nix]
  PKG -->|bundled-skill-filesystem chunk + manifest + agent-browser| TREE[orca-agent-skills store tree<br/>skills/, .claude-plugin/, omp overlay]
  TREE -->|home.file link| STABLE[~/.local/share/orca-agent-skills]
  STABLE --> DECL[declaration: agent id -> env var -> stable path value]
  DECL --> ACT[home.activation.orcaAgentSkills]
  ACT --> HELPER[scripts/orca-agent-skills.js under Orca's bundled Node]
  HELPER -->|runtime reachable| RPC[settings.mutateAgentLaunch environment-set]
  HELPER -->|runtime unreachable| NOTICE[notice; nothing changed]
  RPC --> ORCA[(Orca persists agentDefaultEnv)]
  ORCA -->|agent launch, TUI and chat| ENV[CLAUDE_CODE_PLUGIN_DIRS / OPENCODE_CONFIG_CONTENT / PI_CONFIG_FILES]
  ENV --> H[Claude Code / OpenCode / omp load the tree]
```

### Assumptions

- On NixOS, activation re-runs only when a new Home Manager generation is built, and macOS re-applies on every apply. The KTD2 stable path means a write is needed once, not per generation.
- The Linux deb carries the same `app.asar.unpacked/out/main/chunks/bundled-skill-filesystem-*.js`, `out/cli/runtime/client.js`, `skills/current-manifest.json`, and `skills/agent-browser/` under `opt/Orca/resources`. The U1 build and the U2 check fail loudly if it does not.
- Orca does not rewrite or drop a `CLAUDE_CODE_PLUGIN_DIRS`, `OPENCODE_CONFIG_CONTENT`, or `PI_CONFIG_FILES` entry in `agentDefaultEnv` when it starts or migrates settings. The code read shows it filters only permission-related variables.
- Each harness follows the symlinked stable path when it loads skills. U4 confirms this.

---

## Implementation Units

### U1. Orca agent skill tree package

**Goal:** A store tree with every bundled skill of the pinned Orca, usable as a Claude Code plugin, an OpenCode skills path, and an omp custom skill directory.

**Requirements:** R4, R5, R6; KTD1, KTD2.

**Dependencies:** None.

**Files:**

- `packages/orca-agent-skills.nix` (new)
- `packages/orca-agent-skills-extract.js` (new, the Node extraction script)
- `packages/default.nix` (expose the package if the repo lists packages there)
- `tests/orca-agent-skills.nix` (new build check)

**Approach:**

1. Take the Orca package as input. Resolve the resources directory by platform: `Applications/Orca.app/Contents/Resources` on Darwin and `opt/Orca/resources` on Linux.
2. Run the extraction script with nixpkgs Node. It requires the single `bundled-skill-filesystem-*.js` match, scans its exports for a `{name, text}` list, and hashes each text against the manifest.
3. Write `skills/<name>/SKILL.md` for each manifest skill, and copy `skills/agent-browser/` with `--no-preserve=mode`.
4. Write `.claude-plugin/plugin.json` with a fixed plugin name, plus `omp-overlay.yml` with `skills.customDirectories` set to the KTD2 stable `skills/` path, which the derivation takes as an argument.

**Patterns to follow:** `home/h82/agents/korean-skills.nix` (store skill tree built with `runCommand`), `packages/orca.nix` (platform split).

**Test scenarios:**

- The built tree holds one `skills/<name>/SKILL.md` per manifest entry plus `skills/agent-browser/SKILL.md`, and nothing else under `skills/`.
- Each `SKILL.md` hashes to its manifest `exactSha256`.
- `plugin.json` parses as JSON and names the plugin.
- `omp-overlay.yml` names the stable `skills/` path under `skills.customDirectories`.
- Each `SKILL.md` frontmatter has a non-empty `name` and `description`.
- Mutation: an extraction that drops one skill, or that writes the CLI guide text instead of the installed text, turns the check red.

**Verification:** The package builds for `aarch64-darwin` and `x86_64-linux`, and `tests/orca-agent-skills.nix` passes on each.

### U2. Settings helper through Orca's runtime

**Goal:** A helper that sets the owned per-agent environment variables through the running Orca and changes nothing else.

**Requirements:** R7, R8; KTD4, KTD5, KTD6.

**Dependencies:** None.

**Files:**

- `scripts/orca-agent-skills.js` (new, Node)
- `packages/orca-agent-skills-helper.nix` (new, a wrapper that runs the script under the pinned Orca's bundled Node and passes the package's `out` directory)
- `tests/orca-agent-skills-helper.nix` (new check, running the script under nixpkgs Node against a fake runtime client module)

**Approach:**

1. Take `--orca-out` (the package's `app.asar.unpacked/out`) and `--declared` (agent id to variable to value, plus an optional per-agent argument token).
2. Validate the declaration before loading the client, and refuse to run as root.
3. Construct `RuntimeClient` and check `getOfflineRuntimeAdmission().reachable`. When it is unreachable, print the KTD5 notice and exit 0.
4. For each declared variable, call `settings.mutateAgentLaunch` with `environment-set`. When a fallback argument token is declared, read the current argument string with `settings.getAgentLaunch`, append the token if absent, and write it back with the `arguments` mutation.
5. Exit non-zero when a call returns not-ok or the method is unknown.

**Patterns to follow:** `out/cli/agents/agent-hooks.js` in the Orca package (reachability check, then `client.call` with a timeout), `scripts/agent-settings` (validate before write, root refusal).

**Test scenarios:**

- With a fake client that reports reachable, each declared agent and variable produces exactly one `environment-set` call with the declared value, including `claude-agent-teams`.
- Covers AE4. The helper sends no call that touches a variable or argument outside the declaration.
- With a fake client that reports unreachable, the helper sends no call, prints the notice, and exits 0.
- A not-ok response or an unknown-method error exits non-zero and names the agent and variable.
- A declared fallback token is appended once to an existing argument string, an existing token is not duplicated, and the owner's other arguments stay in order.
- A malformed declaration exits non-zero before the client is constructed.
- Mutation: a helper that skips the call, or one that sends `environment-remove`, turns the check red.

**Verification:** `tests/orca-agent-skills-helper.nix` passes, and the U4 live run shows one real `environment-set` round trip.

### U3. Home Manager wiring

**Goal:** Every apply links the tree at the stable path, declares the owned variables, and runs the U2 helper.

**Requirements:** R1, R2, R6, R8, R10; KTD2, KTD3, KTD5.

**Dependencies:** U1, U2.

**Files:**

- `home/h82/orca.nix` (modify)
- `tests/orca-agent-skills.nix` (extend with a module evaluation check)

**Approach:**

1. Link the U1 tree with `home.file.".local/share/orca-agent-skills".source`.
2. Build the declaration with `pkgs.writeText` from the KTD3 variable map, using only the stable path.
3. Add `home.activation.orcaAgentSkills` after `linkGeneration`, guarded by `DRY_RUN`, that runs the helper.
4. Put the helper on `home.packages` as `orca-agent-skills`.
5. Touch no harness skill root or harness config file (R6).

**Patterns to follow:** `home/h82/agents/claude.nix` `claudeSettings` activation entry, `home/h82/agents/xcode-skills.nix` (a state tree kept outside the skill roots).

**Test scenarios:**

- The evaluated declaration names `claude`, `claude-agent-teams`, `opencode`, `opencode2`, and `omp`, and every value starts with the stable path.
- The declaration text is identical for two different U1 trees, which shows that a pin bump needs no new write.
- The evaluated `home.file` set has no entry under `.claude/skills`, `.config/opencode/skills`, `.omp/agent/skills`, or `.agents/skills` from this module, which proves R6.
- Mutation: an activation block that only echoes the helper command turns the check red.

**Verification:** The check passes on both platforms' check sets, and `./scripts/agent-check` passes.

### U4. Live verification on this Mac

**Goal:** Evidence that each injected variable makes its harness load the tree, that a plain launch does not, and that the runtime write lands.

**Requirements:** R1, R2, R3; KTD3, KTD4.

**Dependencies:** U1, U2.

**Files:** none changed unless the OpenCode fallback in KTD3 is needed. That fallback changes `home/h82/orca.nix` and its check.

**Approach:**

1. With the built U1 tree linked at a scratch stable path, start each harness non-interactively under the same environment variable Orca will set, and confirm that `orca-cli` appears in its skill listing. Use `claude` with `CLAUDE_CODE_PLUGIN_DIRS` and a print-mode prompt, `opencode debug` with `OPENCODE_CONFIG_CONTENT`, and omp with `PI_CONFIG_FILES`.
2. Start the same harnesses without the variable and confirm that no Orca skill appears.
3. For OpenCode, confirm whether a plain `opencode` TUI launch uses a shared background service that would carry the config to other clients. If it does, enable the KTD3 `--standalone` fallback and re-verify. If neither keeps the skills to Orca's launch, stop per the Goal Capsule.
4. Run the built helper once against the running Orca, then confirm through `settings.getAgentLaunch` that the declared variable names appear for each agent.

**Execution note:** Smoke verification against the real harness binaries and the owner's running Orca. Step 4 changes only the declared variables in Orca's settings, which is the shipped behavior. No switch is run.

**Test expectation:** none in the repository. This unit produces runtime evidence recorded in the PR.

**Verification:** For each harness, the PR records the skill listing with and without the variable, and the variable names the runtime reports after step 4.

### U5. Documentation

**Goal:** The docs state the Orca-launch skill exception and the new settings ownership.

**Requirements:** R9.

**Dependencies:** U3.

**Files:**

- `docs/contributing.md` (add the exception next to the shared-skill and registry rules)
- `README.md` (replace "Orca's settings are left to the app." with the narrow ownership)
- `docs/repository-reference.md` (list `orca-agent-skills` among the helpers)
- `CONCEPTS.md` (refine **Skill root** to note skills delivered only through an orchestrating app's launch environment)

**Approach:** State the exception once in `docs/contributing.md`, and cite it from the other files.

**Test expectation:** none -- documentation only, covered by `./scripts/agent-check` markdown lint.

**Verification:** `./scripts/agent-check` passes, and the docs name the owned variables, the stable path, and the KTD5 closed-Orca behavior.

---

## Verification Contract

| Gate | Command or check | Applies to |
| --- | --- | --- |
| Repository checks | `nix develop .#agent-check -c ./scripts/agent-check` | All units |
| Skill tree build | `tests/orca-agent-skills.nix` through the flake checks for both systems | U1, U3 |
| Helper tests | `tests/orca-agent-skills-helper.nix` through the flake checks | U2 |
| Darwin evaluation | `tests/darwin-outputs.nix` still builds with the new module | U3 |
| Live smoke | U4 listings and runtime round trip, recorded in the PR | U4 |
| Owner acceptance | AE1 and AE2 in a live Orca session after the owner applies | After merge |

## Definition of Done

- U1 to U5 are complete, and every check in the Verification Contract passes or is reported with its reason.
- No file under any harness skill root or harness config changes (R6).
- The helper never opens Orca's database and changes only declared variables, which the tests show.
- Code from abandoned attempts is removed from the diff.
- The PR lists what the owner verifies after applying: AE1 and AE2 on each host, and AE3 at the next Orca bump.

## Deferred / Open Questions

These are review items left for the author. They do not block implementation.

### From 2026-12-01 review

- **A hand-typed harness in an agent's pane may still get the skills** — R2 (sessions Orca did not launch do not see the skills) and AE2 (P2, adversarial and feasibility, confidence 75)

  After an Orca-launched agent exits, a harness the owner types into that same pane may still load the skills. The reason is that Orca hands the agent's launch environment to the pane's shell, not only to the agent. Orca's own `CLAUDE_CODE_PLUGIN_DIRS` plugin entry reaches that pane the same way. AE2 checks only a terminal where no agent ran, so this case would pass every planned check. The owner decides whether a pane that Orca opened for an agent counts as part of that agent's launch. If it does not, AE2 must also check that pane after the agent exits, and the case becomes a stop condition.
