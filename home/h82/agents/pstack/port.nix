# Derives the Codex and Pi packages from upstream's Claude Code tree. The skills
# stay upstream's. Only the lines that name the Claude Code adapter change,
# to name the harness's own adapter in this directory.
{
  pkgs,
  tree,
  version,
  plugin,
  marketplace,
  piModels,
  piSubagentExtension,
}:
let
  inherit (pkgs) lib;
  json = name: value: pkgs.writeText name (builtins.toJSON value);

  copyTree = label: command: adapter: destination: ''
    mkdir -p ${destination}
    cp -r ${tree}/. ${destination}/
    chmod -R u+w ${destination}
    rm -r ${destination}/.claude-plugin ${destination}/plugin.json
    cp --no-preserve=mode ${adapter} ${destination}/docs/harness/${baseNameOf adapter}
    # The model sheet is declared in Nix, so the skill that writes one goes.
    rm -r ${destination}/skills/setup-pstack

    find ${destination}/skills -name SKILL.md -exec sed -i \
      '/^In Claude Code, read \[the Claude Code adapter\]/{
        s|Claude Code|${label}|g
        s|harness/claude-code\.md|harness/${baseNameOf adapter}|
      }' {} +
    sed -i '/^pstack is built for Cursor, and it also installs in Claude Code/c\
    pstack is built for Cursor. This copy is ported to ${label}, where each command is written `${command}`. The [${label} adapter](../../docs/harness/${baseNameOf adapter}) maps the Cursor names, and a step that needs a Cursor-only feature is skipped with a one-line note.' \
      ${destination}/skills/poteto-help/SKILL.md
    if ! grep -q 'harness/${baseNameOf adapter}' ${destination}/skills/poteto-mode/SKILL.md ||
      grep -rl 'harness/claude-code\.md' ${destination}/skills; then
      echo 'pstack: upstream changed the line that names the Claude Code adapter' >&2
      exit 1
    fi
  '';

  # Pi's subagent tool selects a model only through the agent file, so each type
  # gets one file per alias, and one without a model that runs on the session's.
  piAgentTypes = {
    poteto-agent = {
      description = "pstack delegate for code-writing and helper tasks in a poteto-mode run";
      body = "agents/poteto-agent.md";
    };
    comment-sicko = {
      description = "pstack comment reviewer, spawned by the no-comments skill";
      body = "agents/comment-sicko.md";
    };
    general-purpose = {
      description = "Subagent with every tool and no preset role";
    };
    explore = {
      description = "Subagent without the edit and write tools";
      tools = "read, grep, find, ls, bash";
    };
  };
  piAgents = lib.concatLists (
    lib.mapAttrsToList (
      type: spec:
      [ (spec // { name = type; }) ]
      ++ lib.mapAttrsToList (
        alias:
        { model, effort }:
        spec
        // {
          name = "${type}-${alias}";
          model = "${model}:${effort}";
        }
      ) piModels
    ) piAgentTypes
  );
  piAgentFile = agent: ''
    {
      cat ${
        pkgs.writeText "${agent.name}-frontmatter" (
          "---\n"
          +
            lib.concatMapStrings
              (key: lib.optionalString (agent ? ${key}) "${key}: ${builtins.toJSON agent.${key}}\n")
              [
                "name"
                "description"
                "tools"
                "model"
              ]
          + "---\n"
        )
      }
      ${lib.optionalString (agent ? body) ''
        printf '\nThe pstack package is at %s. Read %s/docs/harness/pi.md first: it maps the Cursor names below to Pi.\n' "$out" "$out"
        awk 'fences < 2 && /^---$/ { fences++; next } fences >= 2' ${tree}/${agent.body}
      ''}
    } >"$out/agents/${agent.name}.md"
  '';
in
{
  piAgentNames = map (agent: agent.name) piAgents;

  codex = pkgs.runCommand "pstack-codex-${version}" { } ''
    root=$out/plugins/${plugin}
    ${copyTree "Codex" "$pstack:poteto-mode" ./codex.md "$root"}
    install -Dm644 ${
      json "codex-plugin.json" {
        name = plugin;
        inherit version;
        description = "Rigorous agent workflows from cursor/plugins, ported to Codex by these dotfiles.";
        license = "MIT";
        repository = "https://github.com/cursor/plugins";
        skills = "./skills/";
        interface.displayName = plugin;
      }
    } "$root/.codex-plugin/plugin.json"
    install -Dm644 ${
      json "marketplace.json" {
        name = marketplace;
        interface.displayName = plugin;
        plugins = [
          {
            name = plugin;
            source = {
              source = "local";
              path = "./plugins/${plugin}";
            };
            policy = {
              installation = "AVAILABLE";
              authentication = "ON_INSTALL";
            };
            category = "Developer Tools";
          }
        ];
      }
    } "$out/.agents/plugins/marketplace.json"

    # Codex reads this policy where Claude Code and Pi read the frontmatter key.
    grep -lx 'disable-model-invocation: true' "$root"/skills/*/SKILL.md | while read -r skill; do
      mkdir -p "''${skill%/*}/agents"
      printf 'policy:\n  allow_implicit_invocation: false\n' >"''${skill%/*}/agents/openai.yaml"
    done
  '';

  pi = pkgs.runCommand "pstack-pi-${version}" { } ''
    ${copyTree "Pi" "/skill:poteto-mode" ./pi.md "$out"}
    cp ${
      json "pi-package.json" {
        name = plugin;
        inherit version;
        private = true;
        license = "MIT";
        pi = {
          skills = [ "./skills" ];
          extensions = [ "./extensions/subagent/index.ts" ];
        };
      }
    } "$out/package.json"
    mkdir -p "$out/extensions/subagent"
    cp ${piSubagentExtension}/{index,agents}.ts "$out/extensions/subagent/"
    rm "$out"/agents/*.md
    ${lib.concatMapStrings piAgentFile piAgents}
  '';
}
