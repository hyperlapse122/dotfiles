{ pkgs }:

pkgs.stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "node-repl";
  version = "26.1120.50957";

  src = pkgs.fetchurl {
    url = "https://persistent.oaistatic.com/codex-app-prod/linux/deb/pool/main/c/chatgpt/chatgpt_${finalAttrs.version}_amd64.deb";
    hash = "sha256-6Ks435bWBw/V1FgqYGSQY3coJDu1Kentrhmz8KbmZNI=";
  };

  nativeBuildInputs = [
    pkgs.dpkg
    pkgs.makeWrapper
  ];

  dontUnpack = true;
  installPhase = ''
    runHook preInstall

    dpkg-deb --fsys-tarfile "$src" | tar -x ./usr/lib/chatgpt/resources/cua_node/bin/node_repl
    install -Dm755 usr/lib/chatgpt/resources/cua_node/bin/node_repl "$out/bin/node_repl"
    wrapProgram "$out/bin/node_repl" --set NODE_REPL_NODE_PATH "${pkgs.nodejs}/bin/node"

    runHook postInstall
  '';

  meta = {
    description = "OpenAI Node.js REPL MCP server";
    license = pkgs.lib.licenses.unfree;
    platforms = [ "x86_64-linux" ];
    mainProgram = "node_repl";
  };
})
