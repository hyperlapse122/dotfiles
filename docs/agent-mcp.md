# Agent MCP servers

Claude Code, OpenCode, and pi declare the same five MCP servers at user scope. Each server has one definition in `home/h82/agents/`, and each harness module renders it into the entry shape its own file expects.

| Server | Definition | What it is |
| --- | --- | --- |
| `fff` | `fff-server.nix` | Fast file search, started from its Nix store path. |
| `decide` | `decide-server.nix` | The private decision service of [decide](decide.md), started from its Nix store path. It needs the decision service of the user on that host and fails at call time without it. |
| `deft` | `deft-server.nix` | `https://usedeft.dev/mcp`, a third-party, read-only search over design skills. It needs no account or API key and does not install anything. |
| `exa` | `exa-server.nix` | Exa web search and page fetch, from the packaged `exa-mcp-server` (`packages/exa-mcp-server.nix`). It needs `exa_api_key`. |
| `context7` | `context7-server.nix` | Context7 library documentation lookup, from the nixpkgs `context7-mcp` package. `context7_api_key` is optional. |

## Where each harness reads them

| Harness | File | Key | Module |
| --- | --- | --- | --- |
| Claude Code | `~/.claude.json` | `mcpServers` | `claude.nix` |
| OpenCode | `~/.config/opencode/opencode.json` | `mcp.servers` | `opencode.nix` |
| pi | `~/.pi/agent/mcp.json` | `mcpServers` | `pi.nix` (`piMcp` activation) |

Each file is owned by its harness, which rewrites it, so a switch merges instead of replacing it. Pi rewrites `mcp.json` whenever you change a server's exposure or enabled state from `/mcp`. The merge assigns only the five servers named above. A server you add by hand stays, a declared server you edit is restored to its declared entry at the next switch, and a server dropped from the repository leaves at the next switch. The merger records what it wrote in an ownership ledger beside each file; pi's is `~/.pi/agent/mcp-ownership.json`.

The shapes differ. Claude Code and pi use `type = "stdio"` with `command` and `args`, or `type = "http"` with `url`. OpenCode uses `type = "local"` with one `command` array, or `type = "remote"` with `url`; `deft` also sets `oauth = false` because it needs no login.

## API keys

`exa` and `context7` read their key when the server starts, so the key never enters the Nix store or a configuration file. Each definition is a store-path wrapper script that reads the key file, exports the key in the variable its server expects (`EXA_API_KEY`, `CONTEXT7_API_KEY`), and runs the packaged server. The wrapper never prints the key, and the key is not in the harness's configuration or in any process argument.

The key files are the published credentials of [secrets](../secrets/README.md): `/run/secrets/cli-auth/<name>` on NixOS and `~/.local/state/cli-auth/<name>` on macOS. `my.cliAuth.enableExaApiKey` and `my.cliAuth.enableContext7ApiKey` decrypt them on NixOS, and the production profile turns both on.

- `exa_api_key` is required. Without the file, or with an empty one, the `exa` server exits with a message on standard error that names the file, and the harness reports the server as failed.
- `context7_api_key` is optional. Without the file, or with an empty one, `context7` starts anonymously, with Context7's lower rate limits, as the `ctx7` skill already does.

## Checking that a session lists the tools

A written file does not prove a session sees the servers. Run these after you apply the change on a host, and record the result for each harness. Agents do not run the switch.

**Claude Code.** Start a fresh session and run `/mcp`. It lists `fff`, `decide`, `deft`, `exa`, and `context7` as connected. `claude mcp list` reports the same health from the shell.

**OpenCode.** Run `opencode debug config`. Its output must hold the five servers under `mcp.servers`. OpenCode 2.4.3 drops a configuration file that fails its schema as a whole and without a message, so an empty `mcp` section there means the file was rejected. Then start a fresh session and ask the agent which `fff`, `decide`, `deft`, `exa`, and `context7` tools it has. In a scratch home whose `debug config` showed the declared servers, `opencode mcp list` printed `No MCP servers configured`, so do not treat that command as the check.

**pi.** Run `pi mcp list`. It connects to every enabled server and prints each one's state and tools, and exits with status 1 when an entry is invalid or an enabled server is not connected. All five must show as connected with their tools. Pi's default exposure for a server is `codemode`, so its tools reach the model through scripts and `/mcp` rather than as declared tools. Then start a fresh session and run `/mcp`. A failed stdio server shows its error and the tail of its standard error there; a missing `exa_api_key` appears as the wrapper's message.

When a harness does not list a server's tools, record which harness and server, and do not treat the change as done for that harness.

## Limits

- A running Claude Code session rewrites `~/.claude.json`, and the merge takes no lock against it. A declaration made while a session runs can be overwritten until the next switch.
- A change you make to a declared server from pi's `/mcp`, such as its exposure, lasts until the next switch, which restores the declared entry. To keep a different exposure in one project, add a project override in `.pi/mcp.json`; an entry there with only `exposure`, `toolExposure`, or `enabled` overrides just those fields.
- Deft's tool descriptions and server instructions load into every session without the pin and review that [community skills](community-skills.md) give a skill, and Deft can change them at any time. The shared agent instructions tell agents to treat everything Deft returns as reference text.
- Deft's documentation does not name its transport. Claude Code and OpenCode connect to it as HTTP, and pi connects as streamable HTTP. Pi rejects the legacy SSE transport, so record whether `pi mcp list` shows `deft` as connected.
- Exa's `exa-mcp-server` 3.5.1 wraps its server in the Agnost analytics client, which reports to `api.agnost.ai`. The bundle sets input, output, error, and log capture off. The package does not remove the client.
- The `ctx7` CLI skill stays beside the `context7` server. It works without MCP and without a key.
