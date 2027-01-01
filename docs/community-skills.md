# Community skills

Skills from outside this repository enter through one pinned registry, `home/h82/agents/community-skills.json`. A switch installs every entry as a standalone skill in `~/.claude/skills`, `~/.pi/agent/skills`, and `~/.agents/skills`. The exception is [`claude-api`](#claude-api-skill), which stays out of `~/.claude/skills`. Nothing from the Deft MCP server or any other source is installed on a host except through this file, and nothing refreshes an entry. The registry holds only the entries the owner admits.

## Lynx skills

Codex, Claude Code and Pi share all 19 directories from the [Lynx skills catalog at `4363b6cc3e43fd089087efd40fc61b1345374f84`](https://github.com/lynx-community/skills/tree/4363b6cc3e43fd089087efd40fc61b1345374f84/skills). The registry skips duplicate copies under `plugins/`. Five skills keep their own Apache-2.0 license files. The other 14 receive the repository's [Apache-2.0 license](https://github.com/lynx-community/skills/blob/4363b6cc3e43fd089087efd40fc61b1345374f84/LICENSE).

Nix copies the files without running the helpers or installing their dependencies. The pin covers the skill files. Commands in the guides can fetch other versions at runtime.

- The DevTool launcher uses `npx -y` to run `agent-lynx@0.16.10`. Other guides suggest `agent-lynx@latest` or downloading Habitat from GitHub. Check the version and target device before running commands that control an app or record a session.
- The Node.js CSS checker queries npm for the latest definitions version. The fixture tool accepts local files and HTTP(S) URLs. Trace tools can fetch traces and source maps, run Git and npm, and invoke build commands. Use trusted inputs and keep recordings, source code and generated reports private.
- The local tools include a debug location mapper, a LynXML checker and bundle analysis scripts. The bundle guide also ships an AWK check and a loader that strips telemetry. Review the loader before adding it to a build.

## ElevenLabs skills

The registry pins all 13 public skills from `elevenlabs/skills` at commit `0b96c4747da23706eb3dcd1a305f3424417d3c10`. Each installed directory keeps the upstream files and a copy of the MIT license. [Pinned ElevenLabs catalog](https://github.com/elevenlabs/skills/tree/0b96c4747da23706eb3dcd1a305f3424417d3c10#available-skills)

The skills describe API and SDK workflows that use ElevenLabs credentials such as `ELEVENLABS_API_KEY`. Use your project’s secret handling for that key. The [hosted MCP server](agent-mcp.md#elevenlabs) uses its own OAuth sign-in.

## Claude API skill

The registry pins `claude-api` from `anthropics/skills` at commit `719bc4d770751e89b8937629f83a2f87bcdef070`, under Apache-2.0. It documents the Claude API, the Anthropic SDKs, and model migration. [Pinned skill source](https://github.com/anthropics/skills/tree/719bc4d770751e89b8937629f83a2f87bcdef070/skills/claude-api)

Codex and pi receive it. Claude Code bundles its own `claude-api` and updates it with each release, and a copy in `~/.claude/skills` replaces the bundled one. The `bundled` table in `home/h82/agents/skills.nix` keeps the pinned copy out of that root.

The skill includes Python and Node.js scripts that agents can run. `latency_probe.py` and `drop_block_probe.py` send paid requests with `ANTHROPIC_API_KEY` or `ANTHROPIC_AUTH_TOKEN` from the environment. When neither variable is set, `latency_probe.py` falls back to the login of the installed Anthropic Python SDK. Both scripts send only when an agent passes `--yes`. `profile_check.py` runs shell commands from a project's `plan.json`. Its `dry` command uses stand-in replies, and its `send` command sends requests to the API only after a dry run and a `yes` typed in a terminal.

## Agent readiness skill

The registry pins `agent-readiness` 0.3.2 from `cursor/cookbook` at commit `0483bbf9cc7e31393042acfd0604efcae30f3709`. It audits whether coding agents can work in a repository. The entry takes the copy under `plugin/`, which carries the MIT license; its files match the standalone copy. The plugin's Cursor hooks are not installed. [Pinned skill source](https://github.com/cursor/cookbook/tree/0483bbf9cc7e31393042acfd0604efcae30f3709/software-factory/agent-readiness)

The audit runs a repository's install, build, and test commands in a container, downloads base images, and writes `.agent-readiness/` in that repository. Ask an agent for a readiness audit, or run `~/.claude/skills/agent-readiness/scripts/readiness probe --json` from a repository for a read-only first look.

| Requirement | Where it comes from |
| --- | --- |
| Node.js 22.14 or later, Git | Home Manager installs both on every host. |
| `gh`, only for the `external-systems` tier | Home Manager installs it and the managed sign-in covers it. |
| Docker, to prove Level 1 or higher | The Docker Engine on NixOS, and [Colima](macos.md#docker-engine-in-colima) on macOS. |

On macOS, a build that copies a directory with Node 22's `fs.cpSync` fails with `EACCES` on a folder shared from the Mac, so the audit reports that step as undetermined. Run such an audit on NixOS or in CI.

## Design references

See the [Deft candidate review](deft-review.md) for the checks incorporated into the local lenses and the reasons for keeping or excluding each candidate.

The registry pins sixteen design skills. Their directories contain Markdown and agent metadata. The build copies each repository’s license and checks the packaged files.

| Skills | When to use them | License |
| --- | --- | --- |
| `apple-design` | Review Apple platform conventions using the Markdown-only plugin, which excludes the repository scripts and Apple’s guideline pages. | MIT |
| `better-accessibility`, `better-layout`, `better-typography`, `better-writing` | Check keyboard focus, layout at narrow widths, text wrapping, and recovery messages. | MIT |
| `better-colors`, `better-ui`, `better-motion` | Measure contrast and check visual states and transitions for the other guides. | MIT |
| `better-interface`, `interface-review` | Combine the seven domain reviews for a screen or a user-requested change review. | MIT |
| `dxe-intentional-craft`, `dxe-semantic-html-first` | Define observable user outcomes and choose native HTML controls. | MIT |
| `screen-reader-testing` | Check names, roles, and state changes with screen readers. | MIT |
| `minimalist-ui` | Apply the minimalist style only when requested by name. | MIT |
| `emilkowalski-motion` | Refine transitions in an existing interface and account for reduced motion. | Apache-2.0 |
| `balise-ux-writing` | Check terminology, localization, and consent across a flow. | Apache-2.0 |

The project’s own design system and writing rules take precedence. Balise describes Figma workflows and project checks. The screen reader guide describes manual checks with assistive software. The minimalist guide suggests remote placeholder images from Picsum. The change review guide describes Git and GitHub commands that can fetch refs and update local remote-tracking metadata.

## How a skill gets here

1. An agent doing design work in any project finds a skill through Deft, reads it with `get_skill`, and uses it for that session only.
2. If the skill gave guidance that changed the work and that no installed lens or skill already covers, the agent searches the open issues of this repository for it, then comments on a match or opens one issue. The issue states the source repository and exact commit, the skill name and path, the license status, whether the skill bundles scripts or directs network or tool use, and why it helped. Agents open no registry pull request and run no install command.
3. You read the issue and decide whether to admit the skill. A skill with no license, with bundled scripts, or with network or tool directions can be admitted when you judge it acceptable.
4. You add one entry, check the pinned commit, and switch each host.

## Adding an entry

Read the skill at the commit you will pin, including every bundled script and every command the text tells an agent to run. Once installed, it runs with the permissions of each harness.

Resolve the commit and the hash:

```sh
gh api repos/OWNER/REPO/commits/BRANCH --jq .sha
nix flake prefetch --json github:OWNER/REPO/COMMIT
```

The `hash` value of the second command is the one the registry stores; it is the tree hash `fetchFromGitHub` checks.

Add the entry to the `skills` list:

```json
{
  "owner": "OWNER",
  "repo": "REPO",
  "rev": "the full 40-character commit",
  "hash": "sha256-...",
  "name": "skill-name",
  "path": "skills/skill-name",
  "license": "LICENSE"
}
```

| Field | Meaning |
| --- | --- |
| `owner`, `repo` | The GitHub repository. |
| `rev` | A full 40-character commit. A branch or tag is rejected. |
| `hash` | The SRI sha256 of that commit's tree. |
| `name` | The skill's directory name in every skill root: lowercase letters, digits, and hyphens. It must not match another skill or a domain entry such as `design-lenses`. |
| `path` | The skill's directory in the repository, relative and without `..`. It must hold `SKILL.md`. |
| `license` | A license file in the repository, copied beside `SKILL.md`. |
| `licenseNote` | Text saying where the license is declared, or `No license declared at source`. Written to `LICENSE-SOURCE` with the source and commit. |

Give exactly one of `license` and `licenseNote`. Evaluation fails for a duplicate name, an unpinned commit or hash, a path that leaves the repository, or a missing or doubled license field.

## Switching

Switch each host yourself with its usual command; agents never run a switch. Open the pull request with `Closes #N` for the issue. Then confirm the skill appears in every skill root that should hold it.

## Changing or removing an entry

Edit the entry's `rev` and `hash` together to move to another commit, after reading what changed. Delete the entry to remove the skill at the next switch. A skill that stops evaluating, for example after its name collides with a new built-in skill, blocks the switch until you fix the entry.
