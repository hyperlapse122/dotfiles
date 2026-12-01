---
title: Claude Code Advice Agent - Plan
type: feat
date: 2026-11-30
topic: claude-advice-agent
artifact_contract: ce-unified-plan/v1
product_contract_source: ce-brainstorm
execution: code
---

# Claude Code Advice Agent - Plan

## Goal Capsule

- **Objective:** A Claude Code session on either host can get an independent second opinion from a different, stronger model, without the unrestricted advisor tool coming back.
- **Means:** One read-only advice subagent, declared in the flake and placed under `~/.claude/agents/` by Home Manager (KTD1).
- **Product authority:** Issue #338, narrowed by the owner in the brainstorm. The brainstorming and planning agents the issue proposed are not active scope. The Product Contract wins on behavior; KTDs win on mechanism.
- **Open blockers:** None.
- **Execution profile:** One PR, three units: the agent, its flake check, and documentation.
- **Stop conditions:** Stop and report if evaluation shows Home Manager cannot place a single file under `~/.claude/agents/` without owning the directory, or if the agent file needs a field Claude Code does not document.
- **Finishes and ships:** `ce-work` implements, then the `lfg` tail reviews and opens the PR. The owner runs the rebuild; no agent runs `nixos-rebuild switch`, `darwin-rebuild switch`, or `nr switch`.

---

## Product Contract

### Summary

Add one Claude Code subagent that gives a second opinion on request or when the main model judges one useful. It runs on Fable 5.2 at `medium` effort in a fresh context, reads but never edits, and is declared, tested, and documented like the rest of the Claude Code configuration.

### Problem Frame

`home/h82/agents/claude.nix` switches the advisor off with `CLAUDE_CODE_DISABLE_ADVISOR_TOOL = "1"` and retires `advisorModel`, because the advisor had no usage restriction and drained included usage. That closed the drain and also removed the only step where a model outside the working session's assumptions checked its reasoning. The main session runs `opus[1m]` at `medium` effort, so a fresh Opus context would still share the main model's blind spots.

### Key Decisions

- **Advice is the only new agent; brainstorming and planning stay in the main session.** Subagents cannot call `AskUserQuestion`, so a brainstorm there loses its one-question-at-a-time dialogue, and Claude Code already ships a built-in `Plan` agent. Governs R1, R7. (session-settled: user-directed — chosen over adding brainstorming and planning subagents or routing them to subagent sessions by instruction: the dialogue needs the user, and the owner pivoted planning back to the main session.)
- **Fable 5.2 at `medium` effort.** A different and more capable model than the main Opus gives the independent view the owner asked for; `medium` is Claude Code's Fable 5.2 default and keeps uncapped calls from running long. Governs R2. (session-settled: user-approved — chosen over Opus 5.5 at `high` and Fable at `high`: model diversity serves independence, and the owner confirmed Fable is available on the subscription.)
- **The main model decides when to call it, with no call cap.** Governs R4. (session-settled: user-directed — chosen over fixed checkpoints plus user request, and over user request only: the owner wants the advisor's self-triggering behavior back as an explicit agent.)
- **The trigger guidance lives in the agent's description, not the shared instruction template.** The description is what Claude Code reads to decide delegation, and leaving the template alone avoids re-rendering instructions and updating `tests/lib/agent-instruction-receipts.json`. Governs R4.
- **Standalone prompt, no preloaded skill.** Preloading `ce-pov` would load the skill body on every call; the agent can still invoke skills at runtime. Governs R5.

### Requirements

**Agent behavior**

- R1. Exactly one new Claude Code subagent exists for advice; no brainstorming or planning subagent is added.
- R2. The advice agent runs on the `fable` model alias at `effort: medium`, both set explicitly in its definition.
- R3. The advice agent is read-only: its tool set allows reading and searching the repository but no file edits and no shell writes.
- R4. The agent's description tells the main model to use it for a second opinion before committing to an approach, a plan, or a non-obvious diagnosis, and when the user asks for one; it states no call cap.
- R5. The agent's prompt is short, asks for an independent judgment with its reasons and the evidence it read, and preloads no skill.
- R6. A per-invocation `maxTurns` bound of 20 keeps one call from running unbounded (KTD3).

**Placement and lifecycle**

- R7. The agent is declared in the flake next to `home/h82/agents/claude.nix` and present under `~/.claude/agents/` after a rebuild on both the NixOS and nix-darwin hosts, branching on traits or `my.kind` only where needed, never on host names.
- R8. User-added agent files in `~/.claude/agents/` are left untouched by activation.

**Verification and documentation**

- R9. A check in `tests/` asserts the materialized agent file, including its name, model, effort, read-only tool set, and `maxTurns`.
- R10. `README.md` documents the advice agent, its model and effort, and that the advisor stays off.

### Scope Boundaries

- No brainstorming or planning subagent, and no instruction that routes `ce-brainstorm` or `ce-plan` into subagent sessions.
- No change to `CLAUDE_CODE_DISABLE_ADVISOR_TOOL`, `model`, or `effortLevel` in `claude.nix`.
- No change to `CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH` (stays `1`); the advice agent spawns no subagents.
- No equivalent agent for OpenCode or omp. The harness-parity rules in `docs/contributing.md` cover instructions, plugins, MCP servers, and skills, not agents.
- Deferred: measuring the advice agent's usage share or any saving against the advisor.
- Deferred: a call cap, if Fable usage drains faster than expected. The fallback is `model: opus` with `effort: high`.
- Considered and not built: web tools (`WebFetch`, `WebSearch`) for the agent. A second opinion on repository work needs the repository; add them if advice requests start needing external docs.

### Dependencies / Assumptions

- The `fable` alias resolves to Fable 5.2 with a 1M context window, and the owner's subscription can run it.
- Claude Code reads custom agents from `~/.claude/agents/*.md` and does not rewrite them, so a Home Manager-managed file is safe there, unlike `~/.claude/settings.json`.
- Whether Fable draws included usage at its 2x API price ratio over Opus is undocumented; the owner accepts watching usage after the rebuild.
- A subagent on a model other than the session's does not inherit the session effort, which is why R2 sets `effort` explicitly.

### Sources / Research

- `home/h82/agents/claude.nix`: advisor disable, `retiredKeys = [ "advisorModel" ]`, `model = "opus[1m]"`, `effortLevel = "medium"`, `CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH = "1"`.
- `docs/contributing.md`, sections **User-scope harness instructions**, **Harness plugin and skill integration**, and **Testing guidelines**.
- Claude Code docs: <https://code.claude.com/docs/en/sub-agents.md> (frontmatter fields `model`, `effort`, `maxTurns`, `tools`, `skills`; `AskUserQuestion` is unavailable to subagents; spawn depth semantics) and <https://code.claude.com/docs/en/model-config.md> (alias resolution, per-model default effort, effort inheritance).
- Model facts: Fable 5.2 costs $8 / $40 per million tokens against Opus 5.5's $4 / $20. Fable 5.2 at `low` scores close to Fable 5.1 at higher levels, and gains above `high` are uneven. Prompts written for earlier models are often too prescriptive for Fable.

Product Contract preservation: Product Contract unchanged except R6, which now states the bound KTD3 chose; the resolved planning questions were removed.

---

## Planning Contract

### Key Technical Decisions

- KTD1. **One `home.file` entry per agent file, sourced from a markdown file in the repository.** The agent lives at `home/h82/agents/claude-agents/advice.md` and `claude.nix` links it to `.claude/agents/advice.md`. A per-file link leaves every other file in `~/.claude/agents/` alone (R8), while linking the whole directory would make it read-only and hide user agents. Claude Code never rewrites agent files, so a store symlink is safe here, unlike the merged settings files. This mirrors how `skills.nix` links skill directories into `.claude/skills`.
- KTD2. **Tool allowlist `Read`, `Grep`, `Glob`.** An explicit allowlist enforces R3 better than a denylist, because any tool added to Claude Code later stays out by default. `Bash` is excluded because a shell cannot be limited to reads.
- KTD3. **`maxTurns: 20`.** That is enough to read about fifteen files and write a judgment. Hitting the limit ends one long call; it does not cap how often the agent is called.
- KTD4. **A dedicated check, `tests/claude-agents.nix`, that reads the materialized `home-files` output and parses the frontmatter as YAML.** Reading `home-files` follows the Testing guidelines and catches a disabled or retargeted entry, which an option-level read misses. Parsing YAML, not raw text, catches quoted or empty values. Because reading `home-files` pulls in the Home Manager generation closure, the check registers in `hostClosureChecks` in `tests/linux-checks.nix`, next to `agent-instructions`, and on Darwin through the same entry list `tests/darwin-outputs.nix` passes to `agent-instructions.nix`.
- KTD5. **The agent is named `advice`.** That is the name the main model and the user see in `/agents`; it matches the role in issue #338.

### Assumptions

- Claude Code follows a symlinked agent file in `~/.claude/agents/` the same way it follows symlinked skill directories in `~/.claude/skills/`. The owner confirms after the rebuild with `/agents`.
- `effort: medium` and `model: fable` are accepted agent frontmatter values in the installed Claude Code (`packages/claude-code.nix`), per the sub-agents docs.

---

## Implementation Units

### U1. Advice agent definition and placement

- **Goal:** Ship the advice agent file and link it into `~/.claude/agents/` on every Home Manager user environment.
- **Requirements:** R1, R2, R3, R4, R5, R6, R7, R8; KTD1, KTD2, KTD3, KTD5.
- **Dependencies:** None.
- **Files:**
  - `home/h82/agents/claude-agents/advice.md` (new)
  - `home/h82/agents/claude.nix` (add one `home.file` entry)
- **Approach:**
  1. Write the frontmatter with `name: advice`, a `description` that carries R4's trigger wording, `model: fable`, `effort: medium`, `tools` set to the KTD2 allowlist, and `maxTurns: 20`. Leave out `skills`, `permissionMode`, `isolation`, and `background`.
  2. Keep the body short (R5). Ask for an independent read of the question or plan the caller passes, a clear verdict, the reasons, the files or lines it read, and where it disagrees with the caller. Say that it never edits files. Avoid long rule lists, per the Fable prompting guidance.
  3. In `claude.nix`, add `home.file.".claude/agents/advice.md".source` pointing at the new file. Use no host-name or trait branching; the agent applies to every host kind and bootstrap alike.
- **Patterns to follow:** the `home.file` links in `home/h82/agents/skills.nix`. Follow the existing comment style in `claude.nix`: one comment saying why the file can be a store symlink when the settings files cannot.
- **Test scenarios:** covered by U2.
- **Verification:** `nix eval` of a production and a bootstrap user environment shows the `.claude/agents/advice.md` entry, enabled, with its source at the new file.

### U2. Flake check for the materialized agent

- **Goal:** Fail the build when the agent file is missing, retargeted, disabled, or drifts from R2, R3, R6, or KTD5.
- **Requirements:** R9; covers R1 to R8 as listed below; KTD4.
- **Dependencies:** U1.
- **Files:**
  - `tests/claude-agents.nix` (new)
  - `tests/linux-checks.nix` (register in `hostClosureChecks`)
  - `tests/darwin-outputs.nix` (run it on the Darwin entry list)
- **Approach:**
  1. Take entries the way `tests/agent-instructions.nix` does: `self` on Linux through `tests/lib/configurations.nix` `userEntries`, explicit `entries` on Darwin.
  2. Per entry, resolve `home.file` entries by `target`, not attribute name, and require exactly one enabled entry at `.claude/agents/advice.md`.
  3. Read `${home-files}/.claude/agents/advice.md` and parse its frontmatter with a YAML parser (`yq-go`), never awk.
  4. Collect every failure before exiting, and guard every interpolation with an `or` fallback, as `tests/claude.nix` does.
- **Patterns to follow:** `tests/agent-instructions.nix` (entries and `home-files`); `tests/test-audit-skill.nix` (single enabled `home.file` by target); `.compound-engineering/artifacts/solutions/best-practices/nix-check-reads-option-value-not-materialized-output.md`; `.compound-engineering/artifacts/solutions/best-practices/raw-frontmatter-text-check-passes-a-quoted-empty-description.md`; `.compound-engineering/artifacts/solutions/best-practices/unguarded-derivation-interpolation-defeats-nix-check-mutation-testing.md`.
- **Test scenarios:**
  - On every NixOS and Darwin user environment, production and bootstrap, the materialized file exists and is a regular file or a symlink to one.
  - `name` parses to `advice`, `model` to `fable`, `effort` to `medium`, and `maxTurns` to the integer `20`. A quoted empty or missing value for any of them fails.
  - `tools` parses to exactly `Read`, `Grep`, `Glob`. Adding `Edit`, `Write`, `Bash`, or `NotebookEdit` fails, and so does removing `tools`, which would grant every tool.
  - `skills` is absent.
  - `description` is non-empty after YAML parsing.
  - A `home.file` entry with `enable = false`, or one retargeted away from `.claude/agents/advice.md`, fails.
  - An entry whose target is `.claude/agents` as a whole directory fails, protecting R8.
- **Verification:** The check passes on the current tree. Each mutation in the scenarios above turns it red when applied by hand to `advice.md` or `claude.nix`. `check-shards-guard` stays green.

### U3. Documentation

- **Goal:** Document the advice agent so readers know it exists, how it runs, and that the advisor stays off.
- **Requirements:** R10.
- **Dependencies:** U1.
- **Files:**
  - `README.md` (Claude Code bullet)
  - `docs/repository-reference.md` (the `home/h82/` agents paragraph)
- **Approach:**
  1. In `README.md`, extend the Claude Code bullet with one sentence: the read-only `advice` subagent runs on `fable` at `medium` effort, the main model calls it for a second opinion with no call cap, and the advisor stays off.
  2. In `docs/repository-reference.md`, add the agent file's path and that `claude.nix` links it into `~/.claude/agents/`.
- **Test scenarios:** Test expectation: none -- documentation only.
- **Verification:** Both files name the agent, its model and effort, and its path. `./scripts/agent-check` passes.

---

## Verification Contract

| Gate | Command or check | Applies to |
| --- | --- | --- |
| Repository checks | `nix develop .#agent-check -c ./scripts/agent-check` | All units |
| Agent check, Linux | `nix build --no-link .#checks.x86_64-linux.claude-agents` | U1, U2 |
| Agent check, Darwin | The Darwin outputs check that runs `agent-instructions` also runs `claude-agents` | U1, U2 |
| Existing Claude check | `nix build --no-link .#checks.x86_64-linux.claude` stays green | U1 |
| Mutation spot checks | Apply each U2 scenario mutation by hand, confirm red, revert | U2 |
| Owner, after rebuild | `/agents` in a fresh Claude Code session lists `advice` with model Fable | R7 (not run by agents) |

---

## Definition of Done

- U1 to U3 are implemented, and every Verification Contract row an agent can run has passed.
- `tests/claude-agents.nix` is registered and runs on both Linux and Darwin user environments.
- No change to `CLAUDE_CODE_DISABLE_ADVISOR_TOOL`, `model`, `effortLevel`, or `CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH`.
- The diff contains no abandoned experiments or unused files.
- The PR links issue #338 and says its scope was narrowed to the advice agent.
