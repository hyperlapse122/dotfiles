/*
  Check interface:

    import ./tests/rustup-add.nix { inherit pkgs; }

  Runs packages/rustup-add.nix against a stand-in rustup that records what
  it is asked to install:
  - every installed toolchain gets every component or target.
  - a toolchain that fails does not stop the ones after it, and the exit
    status reports the failure.
  - with no toolchain installed, it installs nothing and succeeds.
*/
{ pkgs }:
let
  rustup = pkgs.writeShellScriptBin "rustup" ''
    case "$*" in
      "toolchain list -q") cat "$TOOLCHAINS" ;;
      "-q component add --toolchain "* | "-q target add --toolchain "*)
        echo "$2 ''${*:5}" >>"$INSTALLED"
        [ "$5" != broken ]
        ;;
      *)
        echo "unexpected: rustup $*" >&2
        exit 64
        ;;
    esac
  '';
  helper = pkgs.lib.getExe (import ../packages/rustup-add.nix { inherit pkgs rustup; });
in
pkgs.runCommand "rustup-add-tests" { } ''
  export TOOLCHAINS=$TMPDIR/toolchains INSTALLED=$TMPDIR/installed
  expect() {
    if ! diff -u - "$INSTALLED"; then
      echo "$1" >&2
      exit 1
    fi
  }

  printf '%s\n' stable 1.98.1 >"$TOOLCHAINS"
  : >"$INSTALLED"
  ${helper} target one two
  ${helper} component three
  printf '%s\n' "target stable one two" "target 1.98.1 one two" \
    "component stable three" "component 1.98.1 three" |
    expect "a toolchain did not get every component and target"

  printf '%s\n' broken stable >"$TOOLCHAINS"
  : >"$INSTALLED"
  if ${helper} target one; then
    echo "a failed toolchain was not reported" >&2
    exit 1
  fi
  printf '%s\n' "target broken one" "target stable one" | expect "a failed toolchain stopped the next one"

  echo "no installed toolchains" >"$TOOLCHAINS"
  : >"$INSTALLED"
  ${helper} target one
  expect "targets were added without a toolchain" </dev/null

  touch $out
''
