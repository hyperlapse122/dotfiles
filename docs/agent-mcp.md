# Agent MCP servers

Claude Code, OpenCode, and pi declare the same eight MCP servers at user scope. Pi declares one more, `figma`, because Figma's registration endpoint refuses the client name `pi`, so pi cannot complete the sign-up the other harnesses do. Each server has one definition in `home/h82/agents/`, and each harness module renders it into the entry shape its own file expects.

| Server | Definition | What it is |
| --- | --- | --- |
| `fff` | `fff-server.nix` | Fast file search, started from its Nix store path. |
| `decide` | `decide-server.nix` | The private decision service of [decide](decide.md), started from its Nix store path. It needs the decision service of the user on that host and fails at call time without it. |
| `firecrawl` | `firecrawl-server.nix` | Firecrawl Local's scraper, started as `firecrawl-local mcp` from its Nix store path. See [Firecrawl Local](#firecrawl-local). |
| `deft` | `deft-server.nix` | `https://usedeft.dev/mcp`, a third-party, read-only search over design skills. It needs no account or API key and does not install anything. |
| `jpi-brain` | `jpi-brain-server.nix` | `https://brain.jpi.app/mcp`, JPI Brain. It signs in with OAuth. See [OAuth sign-in](#oauth-sign-in). |
| `second-brain` | `second-brain-server.nix` | `https://brain.h82.dev/mcp`, the Second Brain memory store the shared instructions use. It signs in with OAuth. See [OAuth sign-in](#oauth-sign-in). |
| `exa` | `exa-server.nix` | `https://mcp.exa.ai/mcp`, Exa's remote web search and page fetch. It sends `exa_api_key` as a Bearer token, and answers without one. |
| `context7` | `context7-server.nix` | `https://mcp.context7.com/mcp`, Context7's remote library documentation lookup. It sends `context7_api_key` as a Bearer token, and answers without one. |
| `figma` | `figma-server.nix` | `https://mcp.figma.com/mcp`, Figma's remote design context. Pi alone declares it, and it signs in with one client registered once for pi. See [Figma](#figma). |

## Where each harness reads them

| Harness | File | Key | Module |
| --- | --- | --- | --- |
| Claude Code | `~/.claude.json` | `mcpServers` | `claude.nix` |
| OpenCode | `~/.config/opencode/opencode.json` | `mcp.servers` | `opencode.nix` |
| pi | `~/.pi/agent/mcp.json` | `mcpServers` | `pi.nix` (`piMcp` activation) |

Each file is owned by its harness, which rewrites it, so a switch merges instead of replacing it. Pi rewrites `mcp.json` whenever you change a server's exposure or enabled state from `/mcp`. The merge assigns only the servers named above. A server you add by hand stays, a declared server you edit is restored to its declared entry at the next switch, and a server dropped from the repository leaves at the next switch. The merger records what it wrote in an ownership ledger beside each file; pi's is `~/.pi/agent/mcp-ownership.json`.

The shapes differ. Claude Code and pi use `type = "stdio"` with `command` and `args`, or `type = "http"` with `url`. OpenCode uses `type = "local"` with one `command` array, or `type = "remote"` with `url`; `deft`, `exa`, and `context7` also set `oauth = false` because each takes no login. `jpi-brain` and `second-brain` leave `oauth` unset so OpenCode keeps its OAuth detection on.

## OAuth sign-in

`jpi-brain` and `second-brain` carry no `Authorization` header, so each harness reads the server's protected resource metadata, finds its authorization server, and signs in with OAuth. The harness stores the tokens itself, outside the repository and the configuration files, and refreshes them. Sign in once per harness and server after the switch:

| Harness | How to sign in |
| --- | --- |
| Claude Code | Run `claude mcp login jpi-brain` or `claude mcp login second-brain`, or `/mcp`, select the server, and choose Authenticate. |
| OpenCode | Run `opencode mcp auth jpi-brain` or `opencode mcp auth second-brain`, or connect from a session. |
| pi | Run `pi mcp login jpi-brain` or `pi mcp login second-brain`, or `/mcp` and Sign in. Pi stores the tokens in `~/.pi/agent/mcp-auth.json`. |

Until you sign in, the server answers `401` and the harness lists it as needing authentication rather than connected.

### Figma

Figma's registration endpoint refuses the client name `pi` with `403` and accepts `Codex`, `Claude Code`, and `opencode`. Pi therefore signs in with one client registered once for it, under the name `Codex`. The client id is the literal in `figma-server.nix` and the secret is the published `figma_mcp_client_secret` file, so neither the id nor the sign-up is repeated on a host.

The client is registered once, from any machine:

```sh
curl -sS -X POST https://api.figma.com/v1/oauth/mcp/register \
  -H 'Content-Type: application/json' \
  -d '{"client_name":"Codex","redirect_uris":["http://127.0.0.1:8765/callback"],"grant_types":["authorization_code","refresh_token"],"response_types":["code"]}'
```

The response holds `client_id` and `client_secret`. Store the secret at `["figma_mcp_client_secret"]` in `secrets/provider-services.yaml` with the prompt-fed pipe that [secrets](../secrets/README.md) prescribes, so the value never reaches an argument or the checkout:

```sh
set -o pipefail
python3 -c 'import getpass, json, warnings; warnings.simplefilter("error", getpass.GetPassWarning); print(json.dumps(getpass.getpass("New value: ")))' \
  | sops set --value-stdin secrets/provider-services.yaml '["figma_mcp_client_secret"]'
```

The loopback redirect URI is fixed at `http://127.0.0.1:8765/callback`, which `callbackPort` in `figma-server.nix` matches. After the switch, run `pi mcp login figma`.

## API keys

`exa` and `context7` are remote streamable-HTTP servers. Each definition returns the URL and `keyFile`, the published key file. Each harness builds `Authorization: Bearer <key>` from that file when it connects, so the key never enters the Nix store, a configuration file, or a process argument. The mechanism differs by harness:

| Harness | Entry | How it reads the key |
| --- | --- | --- |
| Claude Code | `type = "http"`, `url`, `headersHelper` | `headersHelper` is a store-path script (`bearer-header.nix`) that Claude Code runs at each connection. It prints `{"Authorization":"Bearer <key>"}`, or `{}` when the file is missing or empty. |
| OpenCode | `type = "remote"`, `url`, `oauth = false`, `headers.Authorization = "Bearer {file:<keyFile>}"` | OpenCode substitutes `{file:}` when it reads its configuration. A missing or empty file leaves a bare `Bearer`. |
| pi | `type = "http"`, `url`, `headers.Authorization = "!<script>"` | Pi runs the store-path script (`bearer-header.nix`) for the header value. It prints `Bearer <key>`, or a bare `Bearer` when the file is missing or empty, because pi fails the connection when the command prints nothing. |

The scripts print nothing to standard error. The key files are the published credentials of [secrets](../secrets/README.md): `/run/secrets/cli-auth/<name>` on NixOS and `~/.local/state/cli-auth/<name>` on macOS. `my.cliAuth.enableExaApiKey` and `my.cliAuth.enableContext7ApiKey` decrypt them on NixOS, and the production profile turns both on.

Both services work without a key, so a missing or empty key file is not a failure in any harness. A request without a usable credential uses the anonymous limits. A bare `Bearer` counts as anonymous, as no header does. Exa lists `web_search_exa` and `web_fetch_exa` anonymously and more tools with a key. An invalid key is not anonymous: Exa answers `401 Invalid API key` and Context7 answers `Invalid API key` to the tool call, and `pi mcp list` and `claude mcp list` still show the server as connected, because the key is checked at call time.

## Firecrawl Local

`packages/firecrawl-local.nix` builds the `firecrawl-local` crate from its crates.io release with the nixpkgs Rust toolchain, and the agents module puts it on `PATH`. The CLI scrapes, crawls, and maps on this machine: `firecrawl-local scrape https://example.com --markdown`, and `firecrawl-local serve` for the HTTP API on `127.0.0.1:3002`.

`firecrawl-local mcp` starts the local API on a loopback port the system picks and runs the `firecrawl-mcp` server against it over standard input and output. Upstream starts that server with `npx -y firecrawl-mcp`, which downloads the newest release at each start and needs `npx` on `PATH`. The package patches that call to run `packages/firecrawl-mcp.nix`, a release pinned by `scripts/npm-release` in `packages/firecrawl-mcp-release.json`, so the server starts offline and with no `PATH`.

Every harness starts the server with `FIRECRAWL_CLOUD=off`, so no MCP call leaves this machine for Firecrawl Cloud. Scrape, crawl, and map work. Search, the Alexandria tools, and the other cloud tools are still listed and fail when called, and a scrape the local engine cannot finish is not retried in the cloud. The CLI keeps the upstream default, `auto`, unless you set the variable.

The engine renders JavaScript pages with the Google Chrome this user runs, named in `home/h82/dev/chrome-executable.nix`, which Flutter reads too. On macOS that is the Homebrew cask at `/Applications/Google Chrome.app`. On NixOS it is the `google-chrome` package that `home.packages` installs. A wrapper sets `FIRECRAWL_CHROME_PATH` to it as a default, so a value you set yourself wins, and a Chrome update rebuilds only the wrapper.

The update workflow refreshes both pins. `scripts/crate-release` resolves the newest stable `firecrawl-local` on crates.io, checks the `.crate` against the registry's sha256, and writes `packages/firecrawl-local-release.json` with the `Cargo.lock` the crate ships in `packages/firecrawl-local/Cargo.lock`. The build reads that lock file, so the pin carries no vendor hash.

## Checking that a session lists the tools

A written file does not prove a session sees the servers. Run these after you apply the change on a host, and record the result for each harness. Agents do not run the switch.

**Claude Code.** Start a fresh session and run `/mcp`. It lists `fff`, `decide`, `firecrawl`, `deft`, `jpi-brain`, `second-brain`, `exa`, and `context7` as connected once you sign in to `jpi-brain` and `second-brain`. `claude mcp list` reports the same health from the shell.

**OpenCode.** Run `opencode debug config`. Its output must hold the eight servers under `mcp.servers`. OpenCode 2.4.3 drops a configuration file that fails its schema as a whole and without a message, so an empty `mcp` section there means the file was rejected. It prints `Authorization` of `exa` and `context7` as `***`. A missing key file does not reject the file. Then start a fresh session and ask the agent which `fff`, `decide`, `firecrawl`, `deft`, `jpi-brain`, `second-brain`, `exa`, and `context7` tools it has. In a scratch home whose `debug config` showed the declared servers, `opencode mcp list` printed `No MCP servers configured`, so do not treat that command as the check.

**pi.** Run `pi mcp list`. It connects to every enabled server and prints each one's state and tools, and exits with status 1 when an entry is invalid or an enabled server is not connected. All nine must show as connected with their tools, `jpi-brain` and `second-brain` after `pi mcp login`, and `figma` after `pi mcp login figma`. Pi's default exposure for a server is `codemode`, so its tools reach the model through scripts and `/mcp` rather than as declared tools. Then start a fresh session and run `/mcp`. A failed server shows its error there; a header script that fails appears as `Failed to resolve MCP server … header "Authorization" from shell command`.

When a harness does not list a server's tools, record which harness and server, and do not treat the change as done for that harness.

## Limits

- A running Claude Code session rewrites `~/.claude.json`, and the merge takes no lock against it. A declaration made while a session runs can be overwritten until the next switch.
- A change you make to a declared server from pi's `/mcp`, such as its exposure, lasts until the next switch, which restores the declared entry. To keep a different exposure in one project, add a project override in `.pi/mcp.json`; an entry there with only `exposure`, `toolExposure`, or `enabled` overrides just those fields.
- Deft's tool descriptions and server instructions load into every session without the pin and review that [community skills](community-skills.md) give a skill, and Deft can change them at any time. The shared agent instructions tell agents to treat everything Deft returns as reference text.
- Deft's documentation does not name its transport. Claude Code and OpenCode connect to it as HTTP, and pi connects as streamable HTTP. Pi rejects the legacy SSE transport, and `pi mcp list` shows `deft` as connected with four tools.
- `claude mcp list`, `pi mcp list`, and `/mcp` do not prove that a key is valid. They show `exa` and `context7` as connected with an invalid key, because the servers check it when a tool runs. Call a tool, such as `web_search_exa` or `resolve-library-id`, to see `Invalid API key`.
- The `ctx7` CLI skill stays beside the `context7` server. It works without MCP and without a key.
