# Drives scripts/orca-agent-skills.js against a stand-in for Orca's runtime
# client. The stand-in sits where the helper loads the real one
# (<out>/cli/runtime/client.js) and records every construction and call, so the
# checks read what the helper would send to Orca, not how it is written.
{ pkgs }:
let
  fakeClient = pkgs.writeText "client.js" ''
    'use strict';
    const fs = require('node:fs');
    const log = (entry) => fs.appendFileSync(process.env.FAKE_LOG, JSON.stringify(entry) + '\n');
    class RuntimeClient {
      constructor(...args) { log({ constructed: args.slice(2, 4) }); }
      async getOfflineRuntimeAdmission() { return { reachable: process.env.FAKE_REACHABLE === '1' }; }
      async call(method, params) {
        log({ method, params });
        if (process.env.FAKE_FAIL === '1') throw new Error('unknown method');
        return { ok: true, result: {} };
      }
    }
    exports.RuntimeClient = RuntimeClient;
  '';

  declared = pkgs.writeText "declared.json" (
    builtins.toJSON {
      claude.CLAUDE_CODE_PLUGIN_DIRS = "/stable";
      claude-agent-teams.CLAUDE_CODE_PLUGIN_DIRS = "/stable";
      omp.PI_CONFIG_FILES = "/stable/omp.yml";
    }
  );
in
pkgs.runCommand "orca-agent-skills-helper-tests" { nativeBuildInputs = [ pkgs.nodejs ]; } ''
  mkdir -p out/cli/runtime
  cp ${fakeClient} out/cli/runtime/client.js
  helper() { node ${../scripts/orca-agent-skills.js} --orca-out "$PWD/out" --declared "$1"; }
  fail() { echo "orca-agent-skills-helper: $*" >&2; exit 1; }
  calls() { grep -c '"method"' "$FAKE_LOG" || true; }

  # Reachable: one environment-set per declared variable, nothing else, and
  # the client stays on the local runtime whatever the environment selects.
  export FAKE_LOG=$PWD/reachable.log FAKE_REACHABLE=1 ORCA_ENVIRONMENT=remote ORCA_PAIRING_CODE=pair
  helper ${declared} || fail "a reachable apply failed"
  node -e '
    const lines = require("fs").readFileSync(process.argv[1], "utf8").trim().split("\n").map(JSON.parse);
    const sent = lines.filter((l) => l.method).map((l) => [l.method, JSON.stringify(l.params)]).sort();
    const want = [
      ["claude", "CLAUDE_CODE_PLUGIN_DIRS", "/stable"],
      ["claude-agent-teams", "CLAUDE_CODE_PLUGIN_DIRS", "/stable"],
      ["omp", "PI_CONFIG_FILES", "/stable/omp.yml"],
    ].map(([agent, name, value]) => ["settings.mutateAgentLaunch", JSON.stringify({ type: "environment-set", agent, name, value })]).sort();
    if (JSON.stringify(sent) !== JSON.stringify(want)) { console.error(JSON.stringify(sent)); process.exit(1); }
    if (JSON.stringify(lines[0].constructed) !== "[null,null]") { console.error(JSON.stringify(lines[0])); process.exit(1); }
  ' reachable.log || fail "a reachable apply did not send exactly the declared environment-set calls to the local runtime"
  unset ORCA_ENVIRONMENT ORCA_PAIRING_CODE

  # Unreachable: a notice, success, and no calls.
  export FAKE_LOG=$PWD/unreachable.log FAKE_REACHABLE=0
  helper ${declared} > unreachable.out || fail "an unreachable runtime failed the apply"
  [ "$(calls)" = 0 ] || fail "an unreachable runtime still received calls"
  grep -q 'orca-agent-skills' unreachable.out || fail "an unreachable runtime printed no notice"

  # A rejected mutation fails and names what it was setting.
  export FAKE_LOG=$PWD/rejected.log FAKE_REACHABLE=1 FAKE_FAIL=1
  if helper ${declared} 2> rejected.err; then fail "a rejected mutation exited 0"; fi
  grep -q 'CLAUDE_CODE_PLUGIN_DIRS' rejected.err || fail "a rejected mutation did not name the variable"
  unset FAKE_FAIL

  # A malformed declaration fails before any client exists.
  for bad in '{"claude":{"CLAUDE_CODE_PLUGIN_DIRS":1}}' '{"claude":{"bad name":"x"}}' '{"claude":"x"}' '[]'; do
    export FAKE_LOG=$PWD/malformed.log
    rm -f "$FAKE_LOG"
    printf '%s' "$bad" > bad.json
    if helper bad.json 2>/dev/null; then fail "accepted the declaration $bad"; fi
    [ ! -e "$FAKE_LOG" ] || fail "constructed a client for the declaration $bad"
  done

  touch "$out"
''
