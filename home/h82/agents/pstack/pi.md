# pstack in Pi

pstack skills use Cursor names. In Pi, read this file once per session, then map each Cursor name in a skill with the tables below. `<pstack>` means the folder that holds `skills/` and `docs/`. If a Cursor field has no row, drop it and say so. Never pass a field or value the tool schema rejects.

## Tools

| Cursor | Pi |
| --- | --- |
| `Task` | `subagent` with `agent` and `task`. For several agents at once, pass one `tasks` list. It takes at most 8 and runs 4 at a time. |
| `AskQuestion` | Pi has none. Ask in plain text. |
| Open a todolist, or copy steps into the todolist tool | Pi has none. Keep an uncommitted `todo.md` checklist in the work directory. |
| Run another pstack skill (`/name` or "the **name** skill") | Read `<pstack>/skills/<name>/SKILL.md` and follow it. The skill list hides pstack skills. When you tell the user to type it, write `/skill:<name>`. |
| `Grep`, `Glob` | `bash` with `rg`. |
| `/loop` | Pi has none. Repeat a check inside the turn while its stop condition is within reach. Otherwise report the last state you saw and stop. |
| `/deslop`, `control-cli`, `control-ui`, `/create-skill` | Not installed. For `/deslop`, remove AI slop from the diff yourself. To drive an app, use the project's verification skill, or run the app with `bash` and read its real output. |

## Subagent fields

The `subagent` tool takes no model. Each agent name fixes one: `<type>-<alias>`, such as `poteto-agent-sonnet`. A bare `<type>` runs on the session's model and thinking level.

| Cursor | Pi |
| --- | --- |
| `subagent_type: generalPurpose` | `general-purpose-<alias>` |
| `poteto-agent`, `comment-sicko` | `poteto-agent-<alias>`, `comment-sicko-<alias>` |
| `readonly: true` | `explore-<alias>`. It keeps `bash`, so the task also says "do not edit files", and you check `git status` afterward. It has no MCP tools. |
| `readonly: false` | `general-purpose-<alias>` |
| `environment: "cloud"` | Create a worktree with `git worktree add` from the named commit, and pass its absolute path as `cwd`. |
| `environment: "local"` | Omit. |
| `cloud_base_branch: <b>` | Create that worktree from `<b>`. |
| `run_in_background: true` | Pi has none. The call returns when every agent in it is done, so put work that can run together in one `tasks` list. |
| `resume` | Start a new agent and paste the earlier result into its task. |
| `file_attachments` | List the paths in the task. |

## Models

| Cursor | Pi |
| --- | --- |
| The `pstack-models.mdc` rule, `~/.cursor/rules/pstack-models.mdc` | The "pstack model configuration" section of `~/.pi/agent/AGENTS.md`, already in your context. |
| A role value `<model> <effort>`, which this sheet writes as one alias, such as `sonnet` | The `<alias>` in the agent name. The aliases are `opus`, `fable`, `sonnet`, and `haiku`. They name models from four different vendors, not Claude, and each has a fixed effort, so skip a step that raises or lowers effort. |
| `claude-*`, `gemini-*`, `grok-*`, or another slug in a skill | A Cursor default. Use the role's line instead. |
| `auto` or `inherit-parent` | The bare `<type>` name. |
| `/setup-pstack` | Not installed. The dotfiles declare the sheet, in the file its first paragraph names. Tell the user to edit that file and rebuild. |

## Paths

| Cursor | Pi |
| --- | --- |
| `.cursor/skills/`, `~/.cursor/skills/` | `.agents/skills/`, `~/.pi/agent/skills/` |
| `~/.cursor/plugins/`, `.cursor-plugin/plugin.json` | `~/.local/share/agent-plugins/pi-pstack/`, `package.json`. It is read-only. |
| `.cursor/rules/*.mdc`, always-applied rules | `AGENTS.md` |
| `https://github.com/cursor/plugins/blob/main/pstack/<path>` | `<pstack>/<path>` when that file exists. Give the user the URL when they need a link. |
| Transcripts in `~/.cursor/projects/<slug>/agent-transcripts/` | `~/.pi/agent/sessions/--<cwd>--/*.jsonl`, where `<cwd>` is the workspace path without its first `/` and with each other `/` as `-`. Read only this workspace's folder. Subagents save no transcript. |

## Cursor-only features

Pi has no Cursor Automations, Bugbot, Cursor cloud agents, or built-in PR tool. When a step needs one, put one line in your reply, `Skipped in Pi: <step>. <reason>.`, then go on to the next step. Do not stop, ask, or retry. When a later step needs what the skipped step made, leave a placeholder and name it in the line.

- Bugbot comments on a GitHub PR are ordinary review threads, so triage them. Skip a step that starts, waits for, or configures Bugbot when the PR has no Bugbot check or comment.
- For a built-in PR tool, use the forge command that the step gives, such as `gh pr create`. That is not a skip, so write no line.
