{ pkgs }:

let
  system = pkgs.stdenv.hostPlatform.system;
  pins = builtins.fromJSON (builtins.readFile ./node-repl-release.json);
  inherit (pins.${system}) version hash;
  releases = {
    x86_64-linux = {
      url = "https://persistent.oaistatic.com/codex-app-prod/linux/deb/pool/main/c/chatgpt/chatgpt_${version}_amd64.deb";
      extractor = pkgs.dpkg;
      extract = ''
        dpkg-deb --fsys-tarfile "$src" | tar -xO ./usr/lib/chatgpt/resources/cua_node/bin/node_repl
      '';
    };
    aarch64-darwin = {
      url = "https://persistent.oaistatic.com/codex-app-prod/ChatGPT-darwin-arm64-${version}.zip";
      extractor = pkgs.unzip;
      extract = ''
        unzip -p "$src" ChatGPT.app/Contents/Resources/cua_node/bin/node_repl
      '';
    };
  };
  release = releases.${system};
in
pkgs.stdenvNoCC.mkDerivation {
  pname = "node-repl";
  inherit version;
  src = pkgs.fetchurl {
    inherit hash;
    inherit (release) url;
  };

  nativeBuildInputs = [
    release.extractor
    pkgs.makeWrapper
  ];

  dontUnpack = true;
  # Keep the signed Mach-O executable byte-for-byte intact.
  dontFixup = pkgs.stdenv.hostPlatform.isDarwin;

  installPhase = ''
    runHook preInstall

    (
      ${release.extract}
    ) > node_repl
    install -Dm755 node_repl "$out/bin/node_repl"
    wrapProgram "$out/bin/node_repl" --set NODE_REPL_NODE_PATH "${pkgs.nodejs}/bin/node"

    runHook postInstall
  '';

  meta = {
    description = "OpenAI Node.js REPL MCP server";
    license = pkgs.lib.licenses.unfree;
    platforms = builtins.attrNames releases;
    mainProgram = "node_repl";
  };
}
