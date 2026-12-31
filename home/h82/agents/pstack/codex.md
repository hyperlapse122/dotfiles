# pstack in Codex

pstack skills use Cursor names. In Codex, read this file once per session, then map each Cursor name in a skill with the tables below. `<pstack>` means the folder that holds `skills/` and `docs/`. If a Cursor field has no row, drop it and say so. Never pass a field or value the tool schema rejects.

## Tools

| Cursor | Codex |
| --- | --- |
| `Task` | `spawn_agent`. Several calls in one response run at the same time. |
| `AskQuestion` | `request_user_input` when the session offers it. Otherwise ask in plain text. |
| Open a todolist, or copy steps into the todolist tool | `update_plan` |
| Run another pstack skill (`/name` or "the **name** skill") | Read `<pstack>/skills/<name>/SKILL.md` and follow it. The skill list hides pstack skills. When you tell the user to type it, write `$pstack:<name>`. |
| `Grep`, `Glob` | `shell` with `rg`. |
| `/loop` | Codex has none. Repeat a check inside the turn while its stop condition is within reach. Otherwise report the last state you saw and stop. |
| `/deslop`, `control-cli`, `control-ui`, `/create-skill` | Not installed. For `/deslop`, remove AI slop from the diff yourself. To drive an app, use the project's verification skill, or run the app with `shell` and read its real output. |

## Subagent fields

| Cursor | Codex |
| --- | --- |
| `subagent_type: generalPurpose` | `agent_type: "default"` when the schema has the field. Otherwise omit it. |
| `poteto-agent`, `comment-sicko` | No such types. Spawn a default agent whose brief starts with "Read `<pstack>/agents/<type>.md` and follow it", with the absolute path. |
| The `model:` line in `poteto-agent`'s file | A Cursor slug. Ignore it and pass the role's model. |
| `readonly: true` | Say "do not edit files" in the brief, and check `git status` afterward. Codex does not enforce it. |
| `readonly: false` | Omit. |
| `environment: "cloud"` | Create a worktree with `git worktree add` from the named commit, and give the agent its absolute path to work in. |
| `environment: "local"` | Omit. |
| `cloud_base_branch: <b>` | Create that worktree from `<b>`. |
| `run_in_background: true` | Omit. `spawn_agent` returns at once. Use `wait_agent` for the result. |
| `resume` | Spawn a new agent and paste the earlier result into its brief. |
| `file_attachments` | List the paths in the brief. |

Start each agent without the parent's history: `fork_context: false` or `fork_turns: "none"`, whichever the schema has. A thread-limit error is about capacity, not the model. Close a finished agent with `close_agent` when the session has it, then spawn again.

## Models

| Cursor | Codex |
| --- | --- |
| The `pstack-models.mdc` rule, `~/.cursor/rules/pstack-models.mdc` | The "pstack model configuration" section of `~/.codex/AGENTS.md`, already in your context. |
| A role value `<model> <effort>`, such as `gpt-6.2-sol medium` | `model: "gpt-6.2-sol"` and `reasoning_effort: "medium"`, each only when the schema has it. If it has neither, say that the agent ran on the default model. |
| `claude-*`, `gemini-*`, `grok-*`, or another slug in a skill | A Cursor default. Use the role's line instead. |
| `auto` or `inherit-parent` | Omit `model`. |
| "Another vendor" for the cross-judge or a second opinion | Every model here is OpenAI's, so take a different model from the parent's and the winner's, and say that all of them share one vendor. |
| `/setup-pstack` | Not installed. The dotfiles declare the sheet, in the file its first paragraph names. Tell the user to edit that file and rebuild. |

## Paths

| Cursor | Codex |
| --- | --- |
| `.cursor/skills/`, `~/.cursor/skills/` | `.agents/skills/`, `~/.agents/skills/` |
| `~/.cursor/plugins/`, `.cursor-plugin/plugin.json` | `~/.codex/plugins/cache/`, `.codex-plugin/plugin.json`. Never edit the installed plugin. |
| `.cursor/rules/*.mdc`, always-applied rules | `AGENTS.md` |
| `https://github.com/cursor/plugins/blob/main/pstack/<path>` | `<pstack>/<path>` when that file exists. Give the user the URL when they need a link. |
| Transcripts in `~/.cursor/projects/<slug>/agent-transcripts/` | `~/.codex/sessions/YYYY/MM/DD/*.jsonl`. The first line of each file is a `session_meta` record. Read only files whose `payload.cwd` is this workspace or one of its worktrees. |

## Cursor-only features

Codex has no Cursor Automations, Bugbot, Cursor cloud agents, or built-in PR tool. When a step needs one, put one line in your reply, `Skipped in Codex: <step>. <reason>.`, then go on to the next step. Do not stop, ask, or retry. When a later step needs what the skipped step made, leave a placeholder and name it in the line.

- Bugbot comments on a GitHub PR are ordinary review threads, so triage them. Skip a step that starts, waits for, or configures Bugbot when the PR has no Bugbot check or comment.
- For a built-in PR tool, use the forge command that the step gives, such as `gh pr create`. That is not a skip, so write no line.
