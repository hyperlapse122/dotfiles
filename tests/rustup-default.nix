/*
  Check interface:

    import ./tests/rustup-default.nix { inherit pkgs; }

  Runs packages/rustup-default.nix against a stand-in rustup that keeps its
  default toolchain in a file and has a switch for the network:
  - a missing or different default becomes the pinned version. 1.10.0 is a
    different default from 1.10.
  - a default that already matches needs no network.
  - a failed install is reported and keeps the previous default.
*/
{ pkgs }:
let
  rustup = pkgs.writeShellScriptBin "rustup" ''
    case "$*" in
      default)
        if [ ! -s "$DEFAULT" ]; then
          echo "error: no default toolchain is configured" >&2
          exit 1
        fi
        echo "$(cat "$DEFAULT")-x86_64-unknown-linux-gnu (default)"
        ;;
      "-q toolchain install --no-self-update --default "*)
        [ -z "''${OFFLINE:-}" ] || exit 1
        echo "''${!#}" >"$DEFAULT"
        ;;
      *)
        echo "unexpected: rustup $*" >&2
        exit 64
        ;;
    esac
  '';
  helper = pkgs.lib.getExe (import ../packages/rustup-default.nix { inherit pkgs rustup; });
in
pkgs.runCommand "rustup-default-tests" { } ''
  export DEFAULT=$TMPDIR/default
  expect() {
    if [ "$(cat "$DEFAULT")" != "$1" ]; then
      echo "$2: the default is $(cat "$DEFAULT"), not $1" >&2
      exit 1
    fi
  }

  : >"$DEFAULT"
  ${helper} 1.100.1
  expect 1.100.1 "no default was set"

  ${helper} 1.101.0
  expect 1.101.0 "an older default stayed"

  OFFLINE=1 ${helper} 1.101.0
  expect 1.101.0 "a matching default changed"

  if OFFLINE=1 ${helper} 1.102.0; then
    echo "a failed install was not reported" >&2
    exit 1
  fi
  expect 1.101.0 "a failed install moved the default"

  echo 1.10.0 >"$DEFAULT"
  ${helper} 1.10
  expect 1.10 "a version with the same prefix passed for the pinned one"

  touch $out
''
