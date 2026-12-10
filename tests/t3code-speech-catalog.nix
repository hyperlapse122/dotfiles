/*
  Check interface:

    import ./tests/t3code-speech-catalog.nix { inherit pkgs; }

  Asserts that `packages/t3code-speech-release.json` is the speech catalog the
  pinned T3 Code release actually ships, by reading it back out of that
  release's Linux AppImage and diffing.

  The catalog lives inside the bundle rather than in a file beside it, so the
  committed copy can only drift from the release it names. `scripts/t3code-speech-catalog`
  reads the bundle and is tested on its own shapes in
  `tests/test_t3code_speech_catalog.py`; this check runs it against the real
  one. The AppImage is the same hash-pinned asset `packages/t3code.nix`
  installs on NixOS, so the check needs the pinned release and nothing else.

  A failure means the JSON must be refreshed, which
  `nix run .#t3code-speech-catalog` does, or that a model changed upstream and
  `packages/t3code-speech.nix` would fail its fetch.
*/
{ pkgs }:
let
  pins = builtins.fromJSON (builtins.readFile ../packages/t3code-release.json);
  pin = pins.platforms.x86_64-linux;
  src = pkgs.fetchurl {
    url = "https://github.com/pingdotgg/t3code/releases/download/v${pins.version}/${pin.asset}";
    inherit (pin) hash;
  };
  contents = pkgs.appimageTools.extract {
    pname = "t3code";
    inherit (pins) version;
    inherit src;
  };
in
pkgs.runCommand "t3code-speech-catalog-parity" { nativeBuildInputs = [ pkgs.python3 ]; } ''
  python3 ${../scripts/t3code-speech-catalog} ${contents}/resources/app.asar >catalog.json
  if ! diff -u ${../packages/t3code-speech-release.json} catalog.json; then
    echo 'packages/t3code-speech-release.json is not the catalog T3 Code ${pins.version} ships; refresh it with nix run .#t3code-speech-catalog' >&2
    exit 1
  fi
  touch $out
''
