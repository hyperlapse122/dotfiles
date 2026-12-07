# Agent MCP servers

Claude Code and OpenCode declare the same three MCP servers at user scope. Each server has one definition in `home/h82/agents/`, and each harness module renders it into the entry shape its own file expects.

| Server | Definition | What it is |
| --- | --- | --- |
| `fff` | `fff-server.nix` | Fast file search, started from its Nix store path. |
| `decide` | `decide-server.nix` | The private decision service of [decide](decide.md), started from its Nix store path. It needs the decision service of the user on that host and fails at call time without it. |
| `deft` | `deft-server.nix` | `https://usedeft.dev/mcp`, a third-party, read-only search over design skills. It needs no account or API key and does not install anything. |

## Where each harness reads them

| Harness | File | Key | Module |
| --- | --- | --- | --- |
| Claude Code | `~/.claude.json` | `mcpServers` | `claude.nix` |
| OpenCode | `~/.config/opencode/opencode.json` | `mcp.servers` | `opencode.nix` |

Each file is owned by its harness, which rewrites it, so a switch merges instead of replacing it. The merge assigns only the three servers named above. A server you add by hand stays, a declared server you edit is restored to its declared entry at the next switch, and a server dropped from the repository leaves at the next switch. The merger records what it wrote in an ownership ledger beside each file.

The shapes differ. Claude Code uses `type = "stdio"` with `command` and `args`, or `type = "http"` with `url`. OpenCode uses `type = "local"` with one `command` array, or `type = "remote"` with `url`; `deft` also sets `oauth = false` because it needs no login.

## Checking that a session lists the tools

A written file does not prove a session sees the servers. Run these after you apply the change on a host, and record the result for each harness. Agents do not run the switch.

**Claude Code.** Start a fresh session and run `/mcp`. It lists `fff`, `decide`, and `deft` as connected. `claude mcp list` reports the same health from the shell.

**OpenCode.** Run `opencode debug config`. Its output must hold the three servers under `mcp.servers`. OpenCode 2.4.3 drops a configuration file that fails its schema as a whole and without a message, so an empty `mcp` section there means the file was rejected. Then start a fresh session and ask the agent which `fff`, `decide`, and `deft` tools it has. In a scratch home whose `debug config` showed the three servers, `opencode mcp list` printed `No MCP servers configured`, so do not treat that command as the check.

When a harness does not list a server's tools, record which harness and server, and do not treat the change as done for that harness.

## Limits

- A running Claude Code session rewrites `~/.claude.json`, and the merge takes no lock against it. A declaration made while a session runs can be overwritten until the next switch.
- Deft's tool descriptions and server instructions load into every session without the pin and review that [community skills](community-skills.md) give a skill, and Deft can change them at any time. The shared agent instructions tell agents to treat everything Deft returns as reference text.
- Deft's documentation does not name its transport. Both harnesses connect to it as HTTP.
