{ pkgs }:
let
  pythonScriptCheckWith =
    {
      setup ? "",
      modules ? [ ],
      nativeBuildInputs ? [ ],
      python ? pkgs.python3,
    }:
    name: script: test:
    pkgs.runCommand "${name}-tests" { nativeBuildInputs = [ python ] ++ nativeBuildInputs; } ''
      export PYTHONDONTWRITEBYTECODE=1
      mkdir -p scripts tests
      cp ${script} scripts/${baseNameOf script}${
        pkgs.lib.concatMapStrings (module: "\ncp ${module} scripts/${baseNameOf module}") modules
      }
      cp ${test} tests/${baseNameOf test}
      ${setup}
      python tests/${baseNameOf test}
      touch $out
    '';
  pythonScriptCheck = pythonScriptCheckWith { };
  releaseScriptCheck = pythonScriptCheckWith { modules = [ ../scripts/release_pin.py ]; };

in
{
  restore-age-identity =
    pythonScriptCheckWith
      {
        nativeBuildInputs = [ pkgs.age ];
      }
      "restore-age-identity"
      "${
        (import ../packages/gpg-tools.nix { inherit pkgs; }).restoreAgeIdentity
      }/bin/restore-age-identity"
      ./restore-age-identity.py;
  overlay-release =
    pythonScriptCheck "overlay-release" ../scripts/overlay-release
      ./test_overlay_release.py;
  agent-plugin-sync =
    pythonScriptCheck "agent-plugin-sync" ../scripts/agent-plugin-sync
      ./test_agent_plugin_sync.py;
  agent-plugin-release =
    pythonScriptCheck "agent-plugin-release" ../scripts/agent-plugin-release
      ./test_agent_plugin_release.py;
  claude-desktop-release =
    pythonScriptCheck "claude-desktop-release" ../scripts/claude-desktop-release
      ./test_claude_desktop_release.py;
  claude-code-release =
    releaseScriptCheck "claude-code-release" ../scripts/claude-code-release
      ./test_claude_code_release.py;
  mise-release = releaseScriptCheck "mise-release" ../scripts/mise-release ./test_mise_release.py;
  prezto-release =
    pythonScriptCheck "prezto-release" ../scripts/prezto-release
      ./test_prezto_release.py;
  codex-release = releaseScriptCheck "codex-release" ../scripts/codex-release ./test_codex_release.py;
  node-repl-release =
    releaseScriptCheck "node-repl-release" ../scripts/node-repl-release
      ./test_node_repl_release.py;
  orca-release = releaseScriptCheck "orca-release" ../scripts/orca-release ./test_orca_release.py;
  t3code-release =
    releaseScriptCheck "t3code-release" ../scripts/t3code-release
      ./test_t3code_release.py;
  t3code-speech-catalog =
    pythonScriptCheck "t3code-speech-catalog" ../scripts/t3code-speech-catalog
      ./test_t3code_speech_catalog.py;
  npm-release = releaseScriptCheck "npm-release" ../scripts/npm-release ./test_npm_release.py;
  rust-release = pythonScriptCheckWith {
    modules = [ ../scripts/release_pin.py ];
    nativeBuildInputs = [ pkgs.curl ];
  } "rust-release" ../scripts/rust-release ./test_rust_release.py;
  crate-release = pythonScriptCheckWith {
    modules = [ ../scripts/release_pin.py ];
    nativeBuildInputs = [ pkgs.curl ];
  } "crate-release" ../scripts/crate-release ./test_crate_release.py;
  pub-release = pythonScriptCheckWith {
    modules = [ ../scripts/release_pin.py ];
    nativeBuildInputs = [
      pkgs.curl
      pkgs.yq-go
    ];
  } "pub-release" ../scripts/pub-release ./test_pub_release.py;
  synthetic-models-watch = pythonScriptCheckWith {
    modules = [ ../scripts/catalog_snapshot.py ];
    setup = ''
      mkdir -p home/h82/agents
      cp ${../home/h82/agents/synthetic-catalog.json} home/h82/agents/synthetic-catalog.json
    '';
  } "synthetic-models-watch" ../scripts/synthetic-models-watch ./test_synthetic_models_watch.py;
  # Drives the packaged helper, so a package that lost nokogiri from its
  # interpreter fails here rather than in the update workflow.
  publish-cli-auth = pythonScriptCheckWith {
    setup = ''
      mkdir -p modules/shared
      cp ${../modules/shared/npm-registries.json} modules/shared/npm-registries.json
    '';
  } "publish-cli-auth" ../scripts/publish-cli-auth ./test_publish_cli_auth.py;
  docker-credential-sops =
    pythonScriptCheck "docker-credential-sops" ../scripts/docker-credential-sops
      ./test_docker_credential_sops.py;

}
