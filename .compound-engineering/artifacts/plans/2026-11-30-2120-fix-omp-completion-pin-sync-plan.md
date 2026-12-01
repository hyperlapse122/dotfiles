---
title: "omp completion follows the release pin - Plan"
type: fix
date: 2026-11-30
topic: omp-completion-pin-sync
artifact_contract: ce-unified-plan/v1
product_contract_source: ce-plan-bootstrap
execution: code
---

# omp completion follows the release pin - Plan

## Goal Capsule

- **Objective:** An omp release bump never leaves the repository in a state where `nr switch` fails on the Mac because the zsh completion no longer matches the pinned omp.
- **Means:** The scheduled update workflow regenerates `packages/zsh-completions/_omp` from the new pinned binary and commits it with the pin (KTD1, KTD2).
- **Authority:** Product Contract R-IDs govern behavior; KTDs govern mechanism; units implement both.
- **Execution profile:** One pull request. `lfg` runs `ce-work`, review, `ce-commit-push-pr`, and CI watch; the owner applies host rebuilds.
- **Stop conditions:** `omp completions zsh` cannot run on the update runner; the regenerated file fails the Darwin `cmp` guard or `zsh -n`.
- **Open blockers:** None.

## Product Contract

### Summary

The omp pin and the checked-in `_omp` are updated together by the update workflow, so they cannot drift apart through the normal bump path. The Darwin comparison in `packages/zsh-completions.nix` stays as the backstop for manual pin edits.

### Problem Frame

`packages/zsh-completions.nix` regenerates the completion on Darwin from the pinned omp and `cmp`s it against `packages/zsh-completions/_omp`. The update workflow moves `packages/omp-release.json`, `flake.nix`, and `flake.lock` but not `_omp`, so each omp release that changes the CLI surface (omp 19.3.0 added `gitlab`, `--preset`, `--prepaint`, and more) breaks the next Darwin build. The Linux sandbox cannot execute the pinned binary because it needs nix-ld, which is why the generated copy is checked in at all.

### Requirements

- R1. When the update workflow moves the omp pin, it regenerates `packages/zsh-completions/_omp` from that pinned binary in the same run.
- R2. The regenerated file is committed together with the pin files, so no commit on the update branch has a pin without its matching completion.
- R3. If regeneration fails, the omp pin and `_omp` revert to their pre-update state with a warning, and the flake tag and lock stay unmoved, as a failed `omp-release` already does.
- R4. The Darwin `cmp` guard in `packages/zsh-completions.nix` is unchanged and still fails on drift from any other source.
- R5. The update-workflow shell test covers the regeneration, the commit contents, and the revert on failure.

### Key Decisions

- Pipeline regeneration over a build-time artifact. Governs R1, R2, R3.

### Scope Boundaries

- Not changing how Linux consumes the checked-in `_omp`.
- Not adding a Linux-side drift check; the Darwin guard plus the pipeline cover the bump path. Deferred: a check.yml step that runs the seeded binary on the Ubuntu runner and compares.

## Planning Contract

### Key Technical Decisions

- KTD1. **Regenerate in the update workflow, not at build time.** Making `_omp` a pure build output requires executing the omp binary inside the Nix build on both systems. The Linux sandbox cannot (nix-ld), and the checked-in copy exists because of that. The update job runs on `ubuntu-24.04` outside the Nix sandbox, where the Linux release binary runs directly, and it already owns every other pin refresh. Rejected: build-time generation (breaks Linux builds), import-from-derivation (same sandbox limit), generating from the `omp` flake input's source (needs a Bun build of the CLI just for a script).
- KTD2. **One shape, before the omp relock.** In the omp branch of the update step, right after the pin changes and before the flake tag and relock move, run `nix build .#omp --no-link --print-out-paths`, execute `<out>/bin/omp completions zsh` into `packages/zsh-completions/_omp`, and add that file to the `commit_if_pin_changed omp` file list. A failure restores only `packages/omp-release.json packages/zsh-completions/_omp` with `git checkout --` and prints a `::warning`; restoring `flake.nix` or `flake.lock` would discard edits earlier steps made in the same run.
- KTD3. **Keep the Darwin guard.** It is the only check that runs the macOS build of omp, and it still catches a hand-edited pin.

### Assumptions

- `omp completions zsh` output is identical across the Linux and Darwin builds of the same release. The existing arrangement (Linux-checked-in copy compared on Darwin) already depends on it.
- The Ubuntu runner executes the Linux release binary without nix-ld; `check.yml` already seeds that binary there.

## Implementation Units

### U1. Regenerate `_omp` in the update step

- **Goal:** Satisfy R1-R3.
- **Files:** `.github/workflows/update-dependencies.yml`.
- **Approach:** Add the generation and revert logic described in KTD2 inside the `elif` branch that handles a changed omp pin. Extend the `commit_if_pin_changed omp` call with `packages/zsh-completions/_omp`.
- **Test scenarios:** Covered in U2.
- **Verification:** `bash -n` on the extracted step; U2.

### U2. Extend the update-step shell test

- **Goal:** Satisfy R5.
- **Files:** `tests/update-dependencies-reconcile.sh`.
- **Approach:** Add a `nix build .#omp --no-link --print-out-paths` case to the mocked `nix` that prints a store-like path containing a stub `bin/omp` writing a known completion; assert that after a changed pin `packages/zsh-completions/_omp` holds it and is in the omp commit; add a failure case that asserts the pin files and `_omp` are restored and a warning is printed; the unchanged-pin case asserts `_omp` is untouched.
- **Test scenarios:** pin changed (file regenerated and committed); generation fails (pin reverted, warning, exit 0); pin unchanged (no regeneration).
- **Verification:** `bash tests/update-dependencies-reconcile.sh`.

### U3. Align the checked-in copy and docs

- **Goal:** Leave the tree consistent with the pinned omp now.
- **Files:** `packages/zsh-completions/_omp`, `docs/repository-reference.md` (only if it describes how `_omp` is maintained), the comment in `packages/zsh-completions.nix`.
- **Approach:** Keep the already-regenerated `_omp` for omp 19.3.0. Update the comment so it names the update workflow as the owner of regeneration.
- **Verification:** `nix build` of the completions derivation on Darwin passes its `cmp`.

## Verification Contract

| Check | Command | Applies to |
| --- | --- | --- |
| Repository checks | `./scripts/agent-check` (or `nix develop .#agent-check -c ./scripts/agent-check`) | U1-U3 |
| Update-step test | `bash tests/update-dependencies-reconcile.sh` | U1, U2 |
| Darwin guard | `nr switch` on the Mac, run by the owner | U3 |

## Definition of Done

- A simulated omp bump in the test regenerates and commits `_omp` with the pin; a failed generation reverts all four files.
- `./scripts/agent-check` passes.
- No dead experiment code remains in the diff.

## Risks & Dependencies

- The Ubuntu runner may not run the Linux omp binary directly. Fallback: `nix-ld` is not available there, so the step would fail closed through R3 and the pin would stop moving; check this on the first scheduled run.
