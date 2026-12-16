{ pkgs }:

let
  version = "0.45.1";
  assets = {
    aarch64-darwin = {
      name = "darwin-arm64";
      hash = "2d066f18d715ef7e89eb5bd4026cd2a266e9532c9e1dcd07fe018bdf87183fc7";
    };
    x86_64-linux = {
      name = "linux-x64";
      hash = "02a8212b11c45807eea77cee4dd3cd394f5b7574106d3b7f9d289fc23b934603";
    };
  };
  asset = assets.${pkgs.stdenv.hostPlatform.system};
in
pkgs.stdenvNoCC.mkDerivation {
  pname = "agent-browser";
  inherit version;
  src = pkgs.fetchurl {
    url = "https://github.com/vercel-labs/agent-browser/releases/download/v${version}/agent-browser-${asset.name}";
    hash = "sha256:${asset.hash}";
  };
  dontUnpack = true;
  nativeBuildInputs = pkgs.lib.optionals pkgs.stdenv.hostPlatform.isLinux [ pkgs.autoPatchelfHook ];
  buildInputs = pkgs.lib.optionals pkgs.stdenv.hostPlatform.isLinux [
    pkgs.stdenv.cc.cc.lib
    pkgs.openssl
  ];
  installPhase = ''
    runHook preInstall
    install -Dm755 "$src" "$out/bin/agent-browser"
    runHook postInstall
  '';
  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    "$out/bin/agent-browser" --version | grep -F 'agent-browser ${version}'
    "$out/bin/agent-browser" --help >/dev/null
    runHook postInstallCheck
  '';
  meta = {
    description = "Browser automation CLI for coding agents";
    homepage = "https://agent-browser.dev";
    license = pkgs.lib.licenses.asl20;
    mainProgram = "agent-browser";
    platforms = builtins.attrNames assets;
    sourceProvenance = [ pkgs.lib.sourceTypes.binaryNativeCode ];
  };
}
