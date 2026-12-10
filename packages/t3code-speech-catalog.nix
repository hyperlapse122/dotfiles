/*
  Refresh packages/t3code-speech-release.json from the T3 Code release this
  repository pins.

  The speech catalog lives inside the released bundle rather than in a file
  beside it, so this downloads the pinned Linux AppImage, extracts it, and
  prints the catalog of the bundle inside. The scheduled dependency update runs
  it after a version bump, when the tables and the audio runtime's release tag
  can have moved; nothing else needs it.

  The AppImage is the Linux asset of the same pin the package installs, so the
  catalog describes the build both hosts run only as far as the two bundles
  agree, which is the case the release ships them as one version.

  usage: t3code-speech-catalog [--pin PATH] [--output PATH]
*/
{ pkgs }:
let
  parser = ../scripts/t3code-speech-catalog;
in
pkgs.writeShellApplication {
  name = "t3code-speech-catalog";
  runtimeInputs = [
    pkgs.coreutils
    pkgs.curl
    pkgs.python3
  ];
  text = ''
    pin=packages/t3code-release.json
    output=packages/t3code-speech-release.json

    while [ $# -gt 0 ]; do
      case $1 in
        --pin) pin=$2; shift 2 ;;
        --output) output=$2; shift 2 ;;
        *) echo "t3code-speech-catalog: unknown argument: $1" >&2; exit 2 ;;
      esac
    done

    field() {
      python3 -c '
    import json, sys
    pin, name = sys.argv[1], sys.argv[2]
    with open(pin) as stream:
        document = json.load(stream)
    print(document["version"] if name == "version"
          else document["platforms"]["x86_64-linux"]["asset"])
    ' "$pin" "$1"
    }

    version=$(field version)
    asset=$(field asset)
    work=$(mktemp -d)
    trap 'rm -rf "$work"' EXIT

    curl -fsSL -o "$work/t3code.AppImage" \
      "https://github.com/pingdotgg/t3code/releases/download/v$version/$asset"
    chmod +x "$work/t3code.AppImage"

    # The AppImage extracts itself without mounting anything, so a runner with
    # no FUSE still reads the bundle.
    ( cd "$work" && ./t3code.AppImage --appimage-extract >/dev/null )

    python3 ${parser} "$work/squashfs-root/resources/app.asar" >"$work/catalog.json"
    mv "$work/catalog.json" "$output"
    echo "t3code-speech-catalog: wrote $output for T3 Code $version"
  '';
}
