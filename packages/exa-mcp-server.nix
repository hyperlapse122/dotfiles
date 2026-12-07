# The published tarball ships dist/stdio.cjs, an esbuild bundle that already
# holds every dependency (it requires only Node built-ins, plus ajv paths that
# appear in generated-code strings and an optional `encoding` fallback). So no
# node_modules tree and no package-lock.json: the pinned tarball hash covers
# every byte that runs.
{ pkgs }:

pkgs.stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "exa-mcp-server";
  version = "3.5.1";
  src = pkgs.fetchurl {
    url = "https://registry.npmjs.org/exa-mcp-server/-/exa-mcp-server-${finalAttrs.version}.tgz";
    hash = "sha512-pBIw/msYwD6+sYE5/ZD0SCsLnHXHT656jKEkLYTObSyVnzbT0pfkCvE0km/AmaOaDDNr5hik0qsdYBMx1dUkmw==";
  };
  sourceRoot = "package";
  nativeBuildInputs = [ pkgs.makeWrapper ];
  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall
    # The bundle walks up from its own directory to find skills/, so both
    # keep the layout of the published package.
    mkdir -p "$out/lib/exa-mcp-server"
    cp -r dist skills "$out/lib/exa-mcp-server/"
    install -Dm444 LICENSE "$out/share/licenses/exa-mcp-server/LICENSE"
    makeWrapper ${pkgs.nodejs_24}/bin/node "$out/bin/exa-mcp-server" \
      --add-flags "$out/lib/exa-mcp-server/dist/stdio.cjs" \
      --set NODE_NO_WARNINGS 1
    runHook postInstall
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    # The server reads EXA_API_KEY at start and answers MCP over stdio. A fake
    # key is enough: listing tools never calls Exa.
    request() {
      printf '%s\n' \
        '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-03-26","capabilities":{},"clientInfo":{"name":"check","version":"0"}}}' \
        '{"jsonrpc":"2.0","method":"notifications/initialized"}' \
        '{"jsonrpc":"2.0","id":2,"method":"tools/list"}'
    }
    reply=$(request | EXA_API_KEY=fake "$out/bin/exa-mcp-server")
    printf '%s\n' "$reply" | ${pkgs.jq}/bin/jq -e --slurp '
      .[0].result.serverInfo.version == "${finalAttrs.version}"
      and ([.[1].result.tools[].name] | index("web_search_exa") != null)
    ' >/dev/null
    runHook postInstallCheck
  '';

  meta = {
    description = "Exa web search MCP server";
    homepage = "https://github.com/exa-labs/exa-mcp-server";
    license = pkgs.lib.licenses.mit;
    mainProgram = "exa-mcp-server";
  };
})
