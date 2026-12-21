{ pkgs }:

let
  releases = {
    x86_64-linux = rec {
      version = "26.1120.50957";
      src = pkgs.fetchurl {
        url = "https://persistent.oaistatic.com/codex-app-prod/linux/deb/pool/main/c/chatgpt/chatgpt_${version}_amd64.deb";
        hash = "sha256-6Ks435bWBw/V1FgqYGSQY3coJDu1Kentrhmz8KbmZNI=";
      };
      extractor = pkgs.dpkg;
      extract = ''
        dpkg-deb --fsys-tarfile "$src" | tar -xO ./usr/lib/chatgpt/resources/cua_node/bin/node_repl
      '';
    };
    aarch64-darwin = rec {
      version = "26.1215.41732";
      src = pkgs.fetchurl {
        url = "https://persistent.oaistatic.com/codex-app-prod/ChatGPT-darwin-arm64-${version}.zip";
        hash = "sha256-oq/LKDzYQe1wl5Zkud59EU9i9w2SAHb3zUR/v8wStqg=";
      };
      extractor = pkgs.unzip;
      extract = ''
        unzip -p "$src" ChatGPT.app/Contents/Resources/cua_node/bin/node_repl
      '';
    };
  };
  release = releases.${pkgs.stdenv.hostPlatform.system};
in
pkgs.stdenvNoCC.mkDerivation {
  pname = "node-repl";
  inherit (release) version src;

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
