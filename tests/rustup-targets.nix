/*
  Check interface:

    import ./tests/rustup-targets.nix { inherit pkgs; }

  Runs packages/rustup-targets.nix against a stand-in rustup that records what
  it is asked to install:
  - every installed toolchain gets every target.
  - a toolchain that fails does not stop the ones after it, and the exit
    status reports the failure.
  - with no toolchain installed, it installs nothing and succeeds.
*/
{ pkgs }:
let
  rustup = pkgs.writeShellScriptBin "rustup" ''
    case "$*" in
      "toolchain list -q") cat "$TOOLCHAINS" ;;
      "-q target add --toolchain "*)
        shift 4
        echo "$*" >>"$INSTALLED"
        [ "$1" != broken ]
        ;;
      *)
        echo "unexpected: rustup $*" >&2
        exit 64
        ;;
    esac
  '';
  helper = pkgs.lib.getExe (import ../packages/rustup-targets.nix { inherit pkgs rustup; });
in
pkgs.runCommand "rustup-targets-tests" { } ''
  export TOOLCHAINS=$TMPDIR/toolchains INSTALLED=$TMPDIR/installed
  expect() {
    if ! diff -u - "$INSTALLED"; then
      echo "$1" >&2
      exit 1
    fi
  }

  printf '%s\n' stable 1.98.1 >"$TOOLCHAINS"
  : >"$INSTALLED"
  ${helper} one two
  printf '%s\n' "stable one two" "1.98.1 one two" | expect "a toolchain did not get every target"

  printf '%s\n' broken stable >"$TOOLCHAINS"
  : >"$INSTALLED"
  if ${helper} one; then
    echo "a failed toolchain was not reported" >&2
    exit 1
  fi
  printf '%s\n' "broken one" "stable one" | expect "a failed toolchain stopped the next one"

  echo "no installed toolchains" >"$TOOLCHAINS"
  : >"$INSTALLED"
  ${helper} one
  expect "targets were added without a toolchain" </dev/null

  touch $out
''
