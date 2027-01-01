#!/usr/bin/env bash
set -euo pipefail

target=${1:-}
if [[ -z $target || ! -x $target ]]; then
  printf 'macos-bwrap: FAIL: command is not executable: %s\n' "${target:-<missing>}" >&2
  exit 1
fi

scratch=$(mktemp -d "${TMPDIR:-/tmp}/macos-bwrap-tests.XXXXXX")
trap 'rm -rf -- "$scratch"' EXIT

fail() { printf 'macos-bwrap: FAIL: %s\n' "$*" >&2; exit 1; }
pass() { printf 'macos-bwrap: ok - %s\n' "$*"; }

fake_bin=$scratch/bin
mkdir -p "$fake_bin"
cat >"$fake_bin/docker" <<'EOF'
#!/bin/sh
printf '%s\0' "$@" >"$MACOS_BWRAP_TEST_CAPTURE"
exit "${MACOS_BWRAP_TEST_STATUS:-0}"
EOF
chmod +x "$fake_bin/docker"

real=$scratch/real\ tree
link=$scratch/link\ tree
mkdir -p "$real"
ln -s "$real" "$link"
physical=$(cd "$real" && pwd -P)
capture=$scratch/argv
fake_status=0
rc=0

run_cli() {
  rm -f "$capture"
  if (cd "$link" && PATH="$fake_bin:$PATH" \
    MACOS_BWRAP_TEST_CAPTURE="$capture" \
    MACOS_BWRAP_TEST_STATUS="$fake_status" \
    "$target" "$@") >"$scratch/stdout" 2>"$scratch/stderr"
  then
    rc=0
  else
    rc=$?
  fi
}

assert_help_mentions() {
  local text=$1
  grep -Fq -- "$text" "$scratch/stdout" ||
    fail "help does not mention '$text': $(cat "$scratch/stdout")"
}

run_cli --help
[[ $rc -eq 0 ]] || fail "--help exited $rc: $(cat "$scratch/stderr")"
[[ ! -e $capture ]] || fail '--help started a container'
assert_help_mentions 'Usage: macos-bwrap'
assert_help_mentions '/workspace'
assert_help_mentions 'bubblewrap'
assert_help_mentions 'bwrap --version && bwrap --unshare-all --ro-bind / / true'

run_cli -h
[[ $rc -eq 0 ]] || fail "-h exited $rc: $(cat "$scratch/stderr")"
[[ ! -e $capture ]] || fail '-h started a container'
pass 'help documents the workflow without starting a container'

run_cli
[[ $rc -eq 0 ]] || fail "the default smoke command exited $rc: $(cat "$scratch/stderr")"
[[ -f $capture ]] || fail 'the default smoke command did not start a container'
mapfile -d '' argv <"$capture"
[[ ${#argv[@]} -eq 21 && ${argv[18]} == sh && ${argv[19]} == -c &&
   ${argv[20]} == 'bwrap --version && bwrap --unshare-all --ro-bind / / true' ]] ||
  fail "no command did not select the namespace smoke test: ${argv[*]}"
pass 'no command selects the version and namespace smoke test'

run_cli -- printf '%s' 'hello world'
[[ $rc -eq 0 ]] || fail "-- command exited $rc: $(cat "$scratch/stderr")"
[[ -f $capture ]] || fail 'the fake container did not run'
mapfile -d '' argv <"$capture"
[[ ${#argv[@]} -eq 21 ]] ||
  fail "container received ${#argv[@]} arguments: ${argv[*]}"
[[ ${argv[0]} == run && ${argv[1]} == --rm ]] ||
  fail "container did not start with 'run --rm': ${argv[*]}"
[[ ${argv[2]} == --security-opt && ${argv[3]} == seccomp=unconfined &&
   ${argv[4]} == --security-opt && ${argv[5]} == apparmor=unconfined ]] ||
  fail "the container profiles still block user namespaces: ${argv[*]}"
[[ ${argv[6]} == --mount &&
   ${argv[7]} == "type=bind,source=$physical,target=/workspace" ]] ||
  fail "mount is not the physical cwd at /workspace: '${argv[7]}'"
[[ ${argv[8]} == --workdir && ${argv[9]} == /workspace ]] ||
  fail "workdir is not /workspace: '${argv[8]}' '${argv[9]}'"
[[ ${argv[10]} == --entrypoint && ${argv[11]} == /bin/sh ]] ||
  fail "entrypoint is not /bin/sh: '${argv[10]}' '${argv[11]}'"
[[ ${argv[12]} == docker.io/library/node:26.12.1-bookworm ]] ||
  fail "unexpected guest image: '${argv[12]}'"
[[ ${argv[13]} == -c && -n ${argv[14]} ]] ||
  fail "guest bootstrap is missing: '${argv[13]}' '${argv[14]}'"
sh -n -c "${argv[14]}" || fail 'guest bootstrap has invalid POSIX shell syntax'
[[ ${argv[15]} == macos-bwrap ]] ||
  fail "guest positional name is not macos-bwrap: '${argv[15]}'"
[[ ${argv[16]} == "$(id -u)" && ${argv[17]} == "$(id -g)" ]] ||
  fail "host uid/gid did not reach the guest: '${argv[16]}' '${argv[17]}'"
[[ ${argv[18]} == printf && ${argv[19]} == '%s' && ${argv[20]} == 'hello world' ]] ||
  fail "command arguments changed after --: '${argv[18]}' '${argv[19]}' '${argv[20]}'"
pass '-- ends options and every command argument reaches container unchanged'

fake_status=37
run_cli bwrap --version
[[ $rc -eq 37 ]] || fail "fake container status $fake_status became $rc"
[[ -f $capture ]] || fail 'the fake container did not run for the exit-status case'
mapfile -d '' argv <"$capture"
[[ ${#argv[@]} -eq 20 && ${argv[15]} == macos-bwrap &&
   ${argv[16]} == "$(id -u)" && ${argv[17]} == "$(id -g)" &&
   ${argv[18]} == bwrap && ${argv[19]} == --version ]] ||
  fail "the exit-status case changed the guest arguments: ${argv[*]}"
pass 'the container exit status is returned unchanged'

printf 'macos-bwrap: all checks passed\n'
