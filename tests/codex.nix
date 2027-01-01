/*
  Check interface:

    import ./tests/codex.nix { inherit pkgs self; }

  Asserts that Codex reaches user `h82` on every Home Manager user
  environment `tests/lib/configurations.nix` yields.

  Verifies, per configuration:
  - the `codex` package is installed with an executable `bin/codex`.
  - `home.activation.codexSettings` exists, runs after installPackages,
    names the packaged merger, uses TOML mode with a ledger, and does not
    swallow its exit status. No Home Manager file targets ~/.codex/config.toml,
    since Codex rewrites it.
  - the declared settings are applied over a divergent seed, preserving
    comments and undeclared keys, and repeated activation is idempotent.
  - the MCP declarations render to the server definitions in
    home/h82/agents/*-server.nix, with store paths for stdio servers and
    JSON header helpers for exa and context7.
  - `home.activation.codexProjectTrusts` runs after codexSettings, adds
    trusted projects for git checkouts under ~/src and ~/.t3/worktrees while
    preserving manual entries, prunes a repository that disappears, and
    leaves the file untouched on a dry run.
  - the built Codex binary accepts the merged config, lists the declared MCP
    servers, and reads a skill linked under ~/.agents/skills.
*/
{
  pkgs,
  self,
  entries ? null,
}:
let
  inherit (pkgs) lib;

  codex = import ../packages/codex.nix { inherit pkgs; };
  pstack = import ../home/h82/agents/pstack {
    inherit pkgs;
    inherit (self) inputs;
  };
  configurations = import ./lib/configurations.nix { inherit pkgs self; };
  executeActivation = import ./lib/agent-activation.nix { inherit pkgs; };
  mcp = import ./lib/mcp-servers.nix { inherit pkgs lib; };
  esc = value: lib.escapeShellArg (toString value);

  expectedSetPaths = [
    {
      path = [ "model" ];
      value = "gpt-6.3-astra";
    }
    {
      path = [ "model_reasoning_effort" ];
      value = "medium";
    }
    {
      path = [ "service_tier" ];
      value = "default";
    }
    {
      path = [
        "agents"
        "default_subagent_model"
      ];
      value = "gpt-6.1-terra";
    }
    {
      path = [
        "agents"
        "default_subagent_reasoning_effort"
      ];
      value = "medium";
    }
    {
      path = [ "mcp_optional_startup_grace_ms" ];
      value = 5000;
    }
    {
      path = [ "check_for_update_on_startup" ];
      value = false;
    }
    {
      path = [
        "features"
        "in_app_updates"
      ];
      value = false;
    }
    {
      path = [
        "features"
        "daemon_auto_start"
      ];
      value = false;
    }
    {
      path = [
        "features"
        "apps"
      ];
      value = false;
    }
    {
      path = [
        "features"
        "memories"
      ];
      value = false;
    }
    {
      path = [
        "features"
        "computer_use"
      ];
      value = false;
    }
    {
      path = [
        "plugins"
        "computer-use@openai-bundled"
        "enabled"
      ];
      value = false;
    }
    {
      path = [
        "plugins"
        "unified-computer-use@openai-bundled"
        "enabled"
      ];
      value = false;
    }
    {
      path = [
        "marketplaces"
        "cursor-plugins"
        "source_type"
      ];
      value = "local";
    }
    {
      path = [
        "marketplaces"
        "cursor-plugins"
        "source"
      ];
      value = toString pstack.codex.marketplaceRoot;
    }
    {
      path = [
        "plugins"
        "pstack@cursor-plugins"
        "enabled"
      ];
      value = true;
    }
  ];

  expectedDeclared = servers: {
    setPaths = expectedSetPaths;
    ownEntries = [
      {
        path = [ "mcp_servers" ];
        entries = {
          node_repl.command = "${import ../packages/node-repl.nix { inherit pkgs; }}/bin/node_repl";
          fff = {
            command = "${pkgs.fff-mcp}/bin/fff-mcp";
            args = [ "--no-update-check" ];
            omit_tools_from = [ "deferred" ];
          };
          simlock = {
            command = "${import ../packages/simlock.nix { inherit pkgs; }}/bin/simlock";
            args = [ "mcp" ];
          };
          dart = {
            inherit (servers.dart) command args;
          };
          decide = {
            command = servers.decide;
            tool_timeout_sec = 1800;
            env_vars = [
              "XDG_RUNTIME_DIR"
              "XDG_CACHE_HOME"
              "XDG_CONFIG_HOME"
              "DECIDE_SOCKET"
              "DECIDE_MODEL"
              "DECIDE_TIMEOUT"
            ];
          };
          firecrawl = {
            command = servers.firecrawl;
            args = [ "mcp" ];
            env.FIRECRAWL_CLOUD = "off";
          };
          deft = {
            url = "https://usedeft.dev/mcp";
            omit_tools_from = [ "deferred" ];
          };
          elevenlabs = {
            url = "https://api.elevenlabs.io/v1/mcp";
          };
          jpi-brain = {
            url = "https://brain.jpi.app/mcp";
          };
          exa = {
            url = servers.exa.url;
            http_headers_helper = servers.exa.claudeHeaders;
          };
          context7 = {
            url = servers.context7.url;
            http_headers_helper = servers.context7.claudeHeaders;
          };
          figma = {
            url = "https://mcp.figma.com/mcp";
          };
        };
      }
    ];
  };

  seed = {
    activationUnmanaged = "keep";
    model = "old-model";
    model_reasoning_effort = "low";
    service_tier = "priority";
    unrelated = "keep me";
    features = {
      apps = true;
      computer_use = true;
      in_app_updates = true;
      daemon_auto_start = true;
      memories = true;
    };
    agents = {
      default_subagent_model = "old-child";
      default_subagent_reasoning_effort = "low";
      max_threads = 3;
    };
    plugins."example@local".enabled = true;
    plugins."computer-use@openai-bundled".enabled = true;
    plugins."unified-computer-use@openai-bundled".enabled = true;
    mcp_servers.local.command = "local-mcp-server";
    projects."/scratch/project".trust_level = "trusted";
  };

  assertUser =
    entry:
    let
      hostName = entry.name;
      userConfig = entry.user;
      home = userConfig.home.homeDirectory or "";
      servers = mcp.servers userConfig;
      codexPkg = lib.findFirst (p: (p.pname or "") == "codex") null (userConfig.home.packages or [ ]);
      settings = userConfig.home.activation.codexSettings or null;
      plugin = userConfig.home.activation.codexPlugin or { };
      trusts = userConfig.home.activation.codexProjectTrusts or null;
      settingsScript = if settings == null then "" else (settings.data or "");
      trustScript = if trusts == null then "" else (trusts.data or "");
      targets = map (file: file.target or "") (lib.attrValues (userConfig.home.file or { }));
      declared = expectedDeclared servers;
    in
    ''
      ${lib.optionalString (codexPkg == null) ''
        echo 'missing codex in user packages on ${hostName}' >&2
        failed=1
      ''}
      ${lib.optionalString (codexPkg != null) ''
        if [ ! -x ${codexPkg}/bin/codex ]; then
          echo 'codex package ships no bin/codex executable on ${hostName}' >&2
          failed=1
        fi
        if [ ${esc codexPkg} != ${esc codex} ]; then
          echo 'codex on ${hostName} is ${esc codexPkg}, expected ${esc codex}' >&2
          failed=1
        fi
      ''}
      ${lib.optionalString (settings == null) ''
        echo 'missing home.activation.codexSettings on ${hostName}' >&2
        failed=1
      ''}
      ${lib.optionalString (settings != null) ''
        if [ ${
          esc (lib.boolToString (lib.elem "installPackages" (settings.after or [ ])))
        } != "true" ]; then
          echo 'home.activation.codexSettings must run after installPackages on ${hostName}' >&2
          failed=1
        fi
        for needle in '/bin/agent-settings' '--format toml' '--declared' '--ledger'; do
          if ! grep -qF -- "$needle" <<<${esc settingsScript}; then
            echo "codexSettings activation lacks $needle on ${hostName}" >&2
            failed=1
          fi
        done
      ''}
      ${lib.optionalString (!(lib.elem "codexSettings" (plugin.after or [ ]))) ''
        echo 'home.activation.codexPlugin must run after codexSettings on ${hostName}' >&2
        failed=1
      ''}
      ${lib.optionalString (trusts == null) ''
        echo 'missing home.activation.codexProjectTrusts on ${hostName}' >&2
        failed=1
      ''}
      ${lib.optionalString (trusts != null) ''
        if [ ${esc (lib.boolToString (lib.elem "codexSettings" (trusts.after or [ ])))} != "true" ]; then
          echo 'home.activation.codexProjectTrusts must run after codexSettings on ${hostName}' >&2
          failed=1
        fi
        for needle in '/bin/agent-settings' 'codex-project-trusts' 'config-trusts-ownership.json'; do
          if ! grep -qF -- "$needle" <<<${esc trustScript}; then
            echo "codexProjectTrusts activation lacks $needle on ${hostName}" >&2
            failed=1
          fi
        done
      ''}
      ${lib.optionalString (lib.elem ".codex/config.toml" targets) ''
        echo 'Home Manager must not target ~/.codex/config.toml on ${hostName}; Codex rewrites it' >&2
        failed=1
      ''}
      ${lib.optionalString (settings != null) (executeActivation {
        script = settingsScript;
        inherit home;
        contract = {
          file = ".codex/config.toml";
          format = "toml";
          declared = declared;
          inherit seed;
          preservePaths = [
            [ "unrelated" ]
            [
              "agents"
              "max_threads"
            ]
            [
              "mcp_servers"
              "local"
              "command"
            ]
            [
              "projects"
              "/scratch/project"
              "trust_level"
            ]
          ];
        };
      })}
    '';

  firstEntry = lib.head (if entries == null then configurations.userEntries else entries);
  runtimeHome = firstEntry.user.home.homeDirectory or "";
  runtimeServers = mcp.servers firstEntry.user;
  runtimeSettings = firstEntry.user.home.activation.codexSettings or { data = ""; };
  runtimePlugin = firstEntry.user.home.activation.codexPlugin or { data = ""; };
  runtimeTrusts = firstEntry.user.home.activation.codexProjectTrusts or { data = ""; };
in
pkgs.runCommand "codex-tests"
  {
    nativeBuildInputs = [
      pkgs.bash
      pkgs.python3
    ];
  }
  ''
    ${lib.optionalString (entries == null) configurations.guard}
    failed=0
    ${lib.concatMapStringsSep "\n" assertUser (
      if entries == null then configurations.userEntries else entries
    )}

    mkdir -p codex-runtime
    printf '%s' ${esc (runtimeSettings.data or "")} >codex-settings.sh
    printf '%s' ${esc (runtimePlugin.data or "")} >codex-plugin.sh
    printf '%s' ${esc (runtimeTrusts.data or "")} >codex-trusts.sh

    python3 - ${esc runtimeHome} ${esc "${codex}/bin/codex"} ${esc "${pkgs.bash}/bin/bash"} <<'PY'
    from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
    import json
    import os
    from pathlib import Path
    import shutil
    import subprocess
    import sys
    import tempfile
    import threading
    import tomllib

    original_home, codex, bash = sys.argv[1:]
    root = Path.cwd() / "codex-runtime"
    home = root / "home"
    (home / ".codex").mkdir(parents=True)
    work = root / "work"
    work.mkdir()

    settings_script = Path("codex-settings.sh").read_text().replace(original_home, str(home))
    trust_script = Path("codex-trusts.sh").read_text().replace(original_home, str(home))
    (root / "settings.sh").write_text(settings_script)
    (root / "trusts.sh").write_text(trust_script)
    plugin_script = root / "plugin.sh"
    plugin_script.write_text(Path("codex-plugin.sh").read_text().replace(original_home, str(home)))

    config = home / ".codex" / "config.toml"
    config.write_text(
        '# keep me\nunrelated = "keep"\n[projects."/scratch/project"]\ntrust_level = "trusted"\n'
        '[mcp_servers.node_repl]\ncommand = "/missing/node_repl"\n'
        '[mcp_servers.node_repl.env]\nNODE_REPL_NODE_PATH = "/missing/node"\n'
    )
    env = dict(os.environ, HOME=str(home), CODEX_HOME=str(home / ".codex"))
    env.pop("DRY_RUN", None)

    def run(script):
        return subprocess.run([bash, "-euo", "pipefail", str(script)], env=env, cwd=home,
                              capture_output=True, text=True)

    result = run(root / "settings.sh")
    assert result.returncode == 0, result.stderr

    source = Path("${pstack.codex.marketplaceRoot}")
    marketplace = "cursor-plugins"
    plugin_id = "pstack@cursor-plugins"
    pinned_plugin = source / "plugins" / "pstack"
    manifest = Path(".codex-plugin/plugin.json")
    version = json.loads((pinned_plugin / manifest).read_text())["version"]
    cache = home / ".codex" / "plugins" / "cache" / marketplace / "pstack" / version

    old_source = root / "old-source"
    for relative in (Path(".agents/plugins"), Path("plugins/pstack")):
        shutil.copytree(source / relative, old_source / relative)
    old_plugin = old_source / "plugins" / "pstack"
    old_plugin.chmod(0o755)
    (old_plugin / "old-source-marker").touch()
    config.write_text(
        config.read_text().replace(str(source), str(old_source))
        + '\n[plugins."other@local"]\nenabled = false\n'
    )
    subprocess.run(
        [codex, "plugin", "add", plugin_id], cwd=home, env=env, check=True,
        capture_output=True, text=True,
    )
    assert (cache / "old-source-marker").is_file()

    # The marketplace this one replaced, installed by an earlier generation.
    retired_source = root / "retired-source"
    shutil.copytree(old_source, retired_source)
    retired_manifest = retired_source / ".agents" / "plugins" / "marketplace.json"
    retired_manifest.chmod(0o644)
    retired_manifest.write_text(retired_manifest.read_text().replace(marketplace, "pstack-claude"))
    config.write_text(
        config.read_text()
        + f'\n[marketplaces.pstack-claude]\nsource_type = "local"\nsource = "{retired_source}"\n'
    )
    subprocess.run(
        [codex, "plugin", "add", "pstack@pstack-claude"], cwd=home, env=env, check=True,
        capture_output=True, text=True,
    )
    retired_cache = cache.parent.parent.parent / "pstack-claude"
    assert retired_cache.is_dir()
    old_config = config.read_bytes()
    subprocess.run(
        [bash, "-euo", "pipefail", str(plugin_script)], cwd=home,
        env={**env, "DRY_RUN": "1"}, check=True,
    )
    assert config.read_bytes() == old_config
    assert (cache / "old-source-marker").is_file()

    for script in (root / "settings.sh", plugin_script):
        result = run(script)
        assert result.returncode == 0, result.stderr

    config_text = config.read_text()
    document = tomllib.loads(config_text)
    assert document["marketplaces"][marketplace]["source"] == str(source)
    assert document["plugins"][plugin_id]["enabled"] is True
    assert document["plugins"]["other@local"]["enabled"] is False
    assert "pstack-claude" not in config_text
    assert not retired_cache.exists()
    assert "# keep me" in config_text
    assert (cache / manifest).read_bytes() == (pinned_plugin / manifest).read_bytes()
    assert (cache / "skills" / "poteto-mode" / "SKILL.md").is_file()
    assert not (cache / "old-source-marker").exists()

    newer_cache = cache.parent / "9999.0.0"
    shutil.copytree(cache, newer_cache)
    result = run(plugin_script)
    assert result.returncode == 0, result.stderr
    assert not newer_cache.exists()

    cache_mtime = (cache / manifest).stat().st_mtime_ns
    result = run(plugin_script)
    assert result.returncode == 0, result.stderr
    assert (cache / manifest).stat().st_mtime_ns == cache_mtime
    assert config.read_text() == config_text

    server = tomllib.loads(config.read_text())["mcp_servers"]["node_repl"]
    requests = [
        {"id": 1, "method": "initialize", "params": {
            "protocolVersion": "2025-06-18", "capabilities": {},
            "clientInfo": {"name": "codex-test", "version": "1"},
        }},
        {"method": "notifications/initialized"},
        {"id": 2, "method": "tools/call", "params": {
            "name": "js", "arguments": {"code": "nodeRepl.write(6 * 7)"},
        }},
    ]
    result = subprocess.run(
        [server["command"]], cwd=home,
        env={**env, "SSL_CERT_FILE": "${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt", **server.get("env", {})},
        input="".join(json.dumps({"jsonrpc": "2.0", **r}) + "\n" for r in requests),
        stdout=subprocess.PIPE, text=True, timeout=30, check=True,
    )
    replies = [json.loads(line) for line in result.stdout.splitlines()]
    reply = next(r for r in replies if r.get("id") == 2)
    assert "NODE_REPL_NODE_PATH" not in server.get("env", {}), server
    assert reply["result"]["content"][0]["text"] == "42", reply

    snapshot = config.read_bytes()
    dry = dict(env, DRY_RUN="1")
    result = subprocess.run([bash, "-euo", "pipefail", str(root / "trusts.sh")], env=dry,
                            cwd=home, capture_output=True, text=True)
    assert result.returncode == 0, result.stderr
    assert config.read_bytes() == snapshot, "dry run changed config.toml"

    repo = home / "src" / "example" / "repo"
    worktree = home / "src" / "example" / "worktree"
    t3worktree = home / ".t3" / "worktrees" / "app" / "branch"
    plain = home / "src" / "example" / "plain"
    for directory in (repo / ".git", worktree, t3worktree):
        directory.mkdir(parents=True, exist_ok=True)
    (worktree / ".git").write_text("gitdir: /tmp/fake\n")
    (t3worktree / ".git").write_text("gitdir: /tmp/fake\n")
    plain.mkdir(parents=True, exist_ok=True)

    result = run(root / "trusts.sh")
    assert result.returncode == 0, result.stderr
    applied = config.read_bytes()
    text = applied.decode()
    assert "# keep me" in text, "trust activation dropped a comment"
    document = tomllib.loads(text)
    for path in (repo, worktree, t3worktree):
        assert document["projects"][str(path)]["trust_level"] == "trusted", path
    assert str(plain) not in document["projects"]
    assert document["projects"]["/scratch/project"]["trust_level"] == "trusted"
    assert document["unrelated"] == "keep"

    result = run(root / "trusts.sh")
    assert result.returncode == 0, result.stderr
    assert config.read_bytes() == applied, "trust activation is not idempotent"

    (worktree / ".git").unlink()
    result = run(root / "trusts.sh")
    assert result.returncode == 0, result.stderr
    document = tomllib.loads(config.read_text())
    assert str(worktree) not in document["projects"], "removed repository was not pruned"
    assert document["projects"]["/scratch/project"]["trust_level"] == "trusted"

    result = subprocess.run([codex, "mcp", "list"], env=env, cwd=home,
                            capture_output=True, text=True)
    assert result.returncode == 0, result.stderr
    for name in ("node_repl", "fff", "simlock", "dart", "decide", "firecrawl", "deft", "elevenlabs", "jpi-brain",
                 "exa", "context7", "figma"):
        assert name in result.stdout, (name, result.stdout)
    document = tomllib.loads(config.read_text())
    for name in ("exa", "context7"):
        helper = document["mcp_servers"][name]["http_headers_helper"]
        assert helper.endswith("-" + name + "-mcp-headers"), (name, helper)
        assert os.access(helper, os.X_OK), helper
    result = subprocess.run([codex, "mcp", "get", "exa"], env=env, cwd=home,
                            capture_output=True, text=True)
    assert result.returncode == 0, result.stderr
    assert "http_headers_helper:" in result.stdout, result.stdout

    requests = []

    class Responses(BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass

        def do_GET(self):
            self.send_error(404)

        def do_POST(self):
            requests.append(self.rfile.read(int(self.headers["Content-Length"])).decode())
            events = [
                {"type": "response.created", "response": {"id": "r"}},
                {"type": "response.completed", "response": {"id": "r", "usage": {
                    "input_tokens": 1, "output_tokens": 1, "total_tokens": 2}}},
            ]
            payload = "".join(f"event: {e['type']}\ndata: {json.dumps(e)}\n\n" for e in events).encode()
            self.send_response(200)
            self.send_header("Content-Type", "text/event-stream")
            self.send_header("Content-Length", str(len(payload)))
            self.end_headers()
            self.wfile.write(payload)

    with ThreadingHTTPServer(("127.0.0.1", 0), Responses) as responses:
        threading.Thread(target=responses.serve_forever, daemon=True).start()
        provider = (
            f'model_providers.probe={{name="probe",base_url="http://127.0.0.1:{responses.server_port}/v1",'
            'wire_api="responses",requires_openai_auth=false}'
        )
        result = subprocess.run(
            [codex, "exec", "--skip-git-repo-check", "-c", provider, "-c", 'model_provider="probe"',
             "-c", "mcp_optional_startup_grace_ms=60000", "hello"],
            env=env, cwd=work, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=120,
        )
        responses.shutdown()
    assert requests, result.stderr
    assert "- mcp__decide" in requests[0], "decide did not connect before the first request"
    assert "mcp__fff__grep(" in requests[0], "the first request does not declare fff's tools"
    assert "mcp__decide__judge(" not in requests[0], "decide's tools are not deferred"

    # Codex follows a symlinked skill directory linked into ~/.agents/skills.
    source_skill = root / "probe-skill-source"
    source_skill.mkdir(parents=True)
    (source_skill / "SKILL.md").write_text(
        "---\nname: probe-skill\ndescription: A probe skill for the listing check.\n---\nProbe.\n"
    )
    skill_root = home / ".agents" / "skills"
    skill_root.mkdir(parents=True)
    (skill_root / "probe-skill").symlink_to(source_skill)
    result = subprocess.run([codex, "debug", "prompt-input", "hello"], env=env, cwd=work,
                            capture_output=True, text=True)
    assert result.returncode == 0, result.stderr
    assert result.stdout.count("- probe-skill:") == 1, result.stdout[:4000]
    PY

    if [ "$failed" != "0" ]; then
      exit 1
    fi
    touch $out
  ''
