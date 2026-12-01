---
title: Closure CI Without a Manual Label - Plan
type: feat
date: 2026-11-30
artifact_contract: ce-unified-plan/v1
product_contract_source: ce-plan-bootstrap
execution: code
---

# Closure CI Without a Manual Label - Plan

## Goal Capsule

- **Objective:** A pull request that changes anything beyond inert documentation collects all the CI evidence the readiness rule asks for on its head without anyone applying a label, so a person or a PR watcher can call it ready from check results alone.
- **Means:** The closure jobs run on every non-docs-only `pull_request` run, and the `full-ci` label and its separate label runs are retired (KTD1, KTD2).
- **Authority:** This plan's Requirements, then KTDs, then units. `AGENTS.md` and `docs/contributing.md` testing and CI-readiness rules apply throughout.
- **Execution profile:** One PR. Touches `.github/workflows/check.yml`, `tests/check-workflow-docs-skip.sh`, `docs/contributing.md`, `docs/repository-reference.md`, `docs/macos.md`, and `README.md`.
- **Stop conditions:** Stop and report if `actionlint` rejects the workflow, or if the PR's own `opened` or `synchronize` run does not include `host-checks`, `vm-checks`, `build`, and `build-darwin`.
- **Finish and ship:** `ce-work` implements. The PR is its own live proof: as a non-docs-only change, its head must carry the four closure jobs with no label applied.

---

## Product Contract

### Summary

Run `host-checks`, `vm-checks`, `build`, and `build-darwin` (with their list jobs `hosts` and `vm-check-names`) on every pull request run whose change is not docs-only, exactly as the light Nix jobs already do. Drop the `full-ci` label path: the `labeled` trigger, the per-run label concurrency group, and every gate that reads the label. Docs-only pull requests keep skipping all Nix jobs. Update the readiness and CI routing docs to match.

### Problem Frame

`docs/contributing.md` makes a pull request ready only when CI on its current head succeeds and, for changes beyond inert documentation, `host-checks`, `vm-checks`, `build`, and `build-darwin` succeed on that head. Those jobs run on a pull request only after someone applies `full-ci`. In practice every recent pull request carries the label (#325, #326, #330, #332, #339), so the gate saves no runner time and costs a manual step plus a second run on each head. A watcher such as `ce-babysit-pr` cannot add the label itself and stops to ask for it, although the need follows mechanically from the diff (issue #337).

### Requirements

**Job routing**

- R1. A `pull_request` run (`opened`, `synchronize`, `reopened`) on a non-docs-only change runs the closure jobs (`hosts`, `host-checks`, `vm-check-names`, `vm-checks`, `build`, `build-darwin`) alongside the light jobs, with no label involved.
- R2. A `pull_request` run on a docs-only change skips the closure and light Nix jobs and still runs `fmt`, `agent-check`, `changes`, and `markdown-lint`.
- R3. When `changes` fails or is skipped on a `pull_request` run, the closure and light jobs still run, so a broken classifier never removes evidence.
- R4. `push` to `main` and `workflow_dispatch` keep running every job.
- R5. A new push to a pull request cancels the previous head's run, closure jobs included, and no run is tied to a label event.

**Readiness documentation**

- R6. `docs/contributing.md`, the CI job routing section of `docs/repository-reference.md`, `README.md`, and `docs/macos.md` describe the closure jobs as running on every non-docs-only pull request, and none tells people to apply `full-ci`.
- R7. The readiness rule keeps its properties: evidence is tied to the current head, jobs skipped by design count as that run's result rather than missing evidence, and a missing builder is pending evidence, never a pass.

### Acceptance Examples

- AE1. **Covers R1.** Given a pull request that changes `flake.nix`, when it is opened with no labels, then its first run includes all four closure jobs on the head.
- AE2. **Covers R2.** Given a pull request that changes only `docs/install.md`, when it is opened, then `markdown-lint` runs and every closure and light Nix job is skipped.
- AE3. **Covers R5.** Given a non-docs-only pull request whose closure jobs are running, when a new commit is pushed, then the previous run is cancelled and the new run includes the closure jobs.
- AE4. **Covers R5.** Given any pull request, when someone adds a label, then no workflow run starts.

### Scope Boundaries

- Considered and not built: a cost guard such as a size or path filter on the Darwin build. Every recent pull request already carried `full-ci`, so runner usage stays about the same; evidence of a runner-minute problem would change this.
- Considered and not built: keeping `full-ci` as a way to force closure jobs on a docs-only change. Inert documentation does not enter any closure, and a manual `workflow_dispatch` on the branch still runs everything.
- The `full-ci` label itself stays defined in the GitHub repository. With no workflow reading it, it is inert; deleting it is a repository-settings action outside this change.

---

## Planning Contract

### Key Technical Decisions

- KTD1. **Run closure jobs directly on `pull_request`, not through an automatically applied label.** A label added with the workflow's `GITHUB_TOKEN` does not start a new workflow run, so issue #337's first and third directions need a personal access token or GitHub App secret with write access, plus a second run on every head. Gating closure jobs on the event and the docs-only classification reaches R1 with no new secret and one run per head (R1, R5).
- KTD2. **Retire the label path entirely.** Remove `labeled` from the `pull_request` trigger types and drop the `-labeled-<run_id>` concurrency suffix, so the group returns to `<workflow>-<ref>` with `cancel-in-progress: true`. Keeping the trigger would start an empty run for every label and keep the label-run concurrency special case alive for no remaining purpose (R5).
- KTD3. **Closure jobs share the light-job gate.** Once the label conjunct is gone, both sets need the same condition: run unless the event is `pull_request` and `changes` succeeded with `docs_only == 'true'`. Reuse one YAML anchor for both sets so they cannot drift. `fmt` and `agent-check` lose their `if`, `changes` runs on every `pull_request` event, and `markdown-lint` keeps only its docs-only condition (R1-R4).
- KTD4. **The test stays behavior-level.** `tests/check-workflow-docs-skip.sh` keeps judging every mutant by the event truth table, never by exact gate strings, per `.compound-engineering/artifacts/solutions/best-practices/mutation-testing-reveals-decorative-nix-check-assertions.md`. The label dimensions leave the truth table, and new mutants cover the failure modes this change could reintroduce.

### High-Level Technical Design

Jobs each event runs after the change:

| Event | Concurrency group | `fmt`, `agent-check` | `changes` | `markdown-lint` | Light and closure jobs |
| --- | --- | --- | --- | --- | --- |
| PR `opened`/`synchronize`/`reopened`, not docs-only | `<wf>-<ref>`, cancels | yes | yes | no | yes |
| Same, docs-only | `<wf>-<ref>`, cancels | yes | yes | yes | no |
| Same, `changes` failed or skipped | `<wf>-<ref>`, cancels | yes | ran or skipped | no | yes |
| `push` to `main`, `workflow_dispatch` | `<wf>-<ref>` | yes | no | no | yes |
| Label added | no run | | | | |

### Assumptions

- The repository owner accepts closure jobs on every non-docs-only pull request, including the `macos-26` Darwin builds, as the issue's acceptance criteria state.
- Nothing outside `check.yml` and the four docs reads the `full-ci` label. `git grep full-ci` finds no other consumer.

---

## Implementation Units

### U1. Workflow routing without the label

- **Goal:** `.github/workflows/check.yml` implements R1-R5.
- **Requirements:** R1-R5, KTD1, KTD2, KTD3.
- **Dependencies:** none.
- **Files:** `.github/workflows/check.yml`.
- **Approach:**
  1. Remove `labeled` from `on.pull_request.types` and reduce `concurrency.group` to `${{ github.workflow }}-${{ github.ref }}`. Rewrite the comment above it to say only that a push cancels the previous run on the ref.
  2. Drop the `if` on `fmt` and `agent-check`, and set `changes` to run on `github.event_name == 'pull_request'` with its label comment removed.
  3. Remove the label conjunct from the light-job anchor and from `markdown-lint`, keeping each job's `!cancelled()` and classifier conditions.
  4. Point `host-checks`, `vm-check-names`, `vm-checks`, `hosts`, `build`, and `build-darwin` at the light-job anchor (KTD3), renaming it if the name `run-light-checks` would mislead, and delete the `run-closure-checks` anchor.
  5. Update the `flake-check` comment that explains the gate, if its wording names label events.
- **Patterns to follow:** the existing `&run-light-checks` anchor and its fail-open comment on `flake-check`.
- **Test expectation:** covered by U2; this unit has no test file of its own.
- **Verification:** `actionlint` passes and U2's truth table holds against the file.

### U2. Behavior test for the new routing

- **Goal:** `ci-workflow-docs-skip` fails on any routing or grouping change that breaks R1-R5.
- **Requirements:** R1-R5, KTD4.
- **Dependencies:** U1.
- **Files:** `tests/check-workflow-docs-skip.sh` (run by `ci-workflow-docs-skip` in `tests/workflow-checks.nix`).
- **Approach:**
  1. In `policy()`, assert the `pull_request` types are exactly `opened`, `synchronize`, `reopened`, and that no job condition or the concurrency group mentions `labeled` or `full-ci`.
  2. Remove the label inputs (`added`, `has_label`, the `contains(...)` substitution) from `evaluate()`, `context()`, and the truth-table loop, and iterate events by `changes` result and `docs_only` value.
  3. Expect closure jobs to match light jobs on every row: run unless the event is `pull_request` with `changes` succeeded and `docs_only == 'true'`.
  4. Replace the concurrency checks with: every `pull_request` action and run id on one ref shares one group, and `push` on `main` matches `workflow_dispatch` on `main`.
  5. Replace the label mutants with the ones under Test scenarios and keep the mutation loop's "survived mutation" failure.
- **Patterns to follow:** the existing `behavior()`, `replace_in`, and `set_key` helpers.
- **Test scenarios:**
  - Covers AE1. `opened`, `synchronize`, and `reopened` with `changes` success and `docs_only` false: closure, light, `fmt`, `agent-check`, and `changes` run, `markdown-lint` does not.
  - Covers AE2. The same actions with `changes` success and `docs_only` true: closure and light jobs skip, `markdown-lint`, `fmt`, `agent-check`, and `changes` run.
  - `changes` result `failure` or `skipped` with any `docs_only` value: closure and light jobs run (R3).
  - `push` and `workflow_dispatch` with every `changes` result: closure and light jobs run, `changes` and `markdown-lint` do not (R4).
  - Covers AE3. Two `synchronize` runs with different run ids on one ref share a group, and `cancel-in-progress` is `true`.
  - Mutants that must fail the behavior check: a closure gate that skips `pull_request` entirely (today's unlabelled behavior), a closure gate that ignores the docs-only skip, a closure gate that skips when `changes` failed, a group that appends `github.run_id`, `cancel-in-progress: false`.
  - Mutant that must fail `policy()`: `labeled` added back to the trigger types (AE4).
- **Verification:** the check passes against U1's workflow, and running it against the `main` version of `check.yml` fails.

### U3. Readiness and routing docs

- **Goal:** The docs describe the new routing and drop the label instruction (R6, R7).
- **Requirements:** R6, R7.
- **Dependencies:** U1.
- **Files:** `docs/contributing.md`, `docs/repository-reference.md`, `README.md`, `docs/macos.md`.
- **Approach:**
  1. `docs/contributing.md`, readiness paragraph: replace "Apply the `full-ci` label and require..." with a rule that `host-checks`, `vm-checks`, `build`, and `build-darwin` must succeed on the head commit, which CI runs for every non-docs-only pull request. Drop the clause about the label run and keep the skipped-jobs and missing-builder sentences (R7).
  2. `docs/contributing.md`, PR-watching paragraph: remove "Label runs count as runs on the head" and the label-based examples of jobs skipped by design, keeping the docs-only example.
  3. `docs/repository-reference.md`, CI job routing: state that pull requests run the closure jobs with the light jobs unless the change is docs-only, and remove the label-run paragraph.
  4. `README.md` heavy closure builds bullet and `docs/macos.md` CI sentence: replace "`full-ci` label" with non-docs-only pull requests.
- **Patterns to follow:** the existing sentence style in each paragraph, edited in place.
- **Test expectation:** none -- prose only; `markdown-lint` and `agent-check` cover formatting.
- **Verification:** `git grep full-ci` outside `.compound-engineering/artifacts/plans/` and `tests/check-workflow-docs-skip.sh` returns nothing.

---

## Verification Contract

| Check | Proves | Applies to |
| --- | --- | --- |
| `nix build .#checks.x86_64-linux.ci-workflow-docs-skip` | `actionlint` plus the truth table, concurrency, and mutation assertions | U1, U2 |
| The same check against `main`'s `check.yml` fails | The test detects the old label-gated routing | U2 |
| `nix develop .#agent-check -c ./scripts/agent-check` | Project checks, including markdown lint, on the changed range | U1-U3 |
| The PR's own CI run on its head | `host-checks`, `vm-checks`, `build`, and `build-darwin` run and succeed with no label applied | R1, AE1 |

---

## Definition of Done

- U1-U3 are implemented and the checks in the Verification Contract pass.
- The PR's head carries a run with all four closure jobs succeeded, and no `full-ci` label was applied to the PR.
- No reference to `full-ci` or label runs remains in the workflow or the docs; the test names them only in its regression assertions.
- No abandoned-attempt code or dead YAML anchors remain in the diff.
