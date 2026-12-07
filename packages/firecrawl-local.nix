# Firecrawl Local: scrape, crawl, and map from one binary, built with the
# nixpkgs Rust toolchain from the crates.io release. scripts/crate-release pins
# the .crate in firecrawl-local-release.json and copies the Cargo.lock it ships
# into firecrawl-local/. `firecrawl-local mcp` starts the local API on a
# loopback port and runs the firecrawl-mcp server against it; upstream starts
# that server with `npx -y firecrawl-mcp`, which fetches an unpinned release at
# every start and needs npx on PATH. The patch runs the pinned store path
# instead. The wrapper names the Chrome the engine renders JavaScript pages
# with, so a Chrome update does not rebuild the crate.
{ pkgs, chromeExecutable }:

let
  source = builtins.fromJSON (builtins.readFile ./firecrawl-local-release.json);
  firecrawlMcp = import ./firecrawl-mcp.nix { inherit pkgs; };
  unwrapped = pkgs.rustPlatform.buildRustPackage (finalAttrs: {
    pname = "firecrawl-local-unwrapped";
    inherit (source) version;
    src = pkgs.fetchurl {
      name = "firecrawl-local-${finalAttrs.version}.tar.gz";
      url = "https://static.crates.io/crates/firecrawl-local/firecrawl-local-${finalAttrs.version}.crate";
      inherit (source) hash;
    };
    cargoLock.lockFile = ./firecrawl-local/Cargo.lock;

    nativeBuildInputs = [ pkgs.pkg-config ];
    buildInputs = [
      pkgs.aws-lc
      pkgs.zstd
    ];

    postPatch = ''
      substituteInPlace src/main.rs \
        --replace-fail 'tokio::process::Command::new(npx)' 'tokio::process::Command::new("${pkgs.lib.getExe firecrawlMcp}")' \
        --replace-fail '.args(["-y", &package])' ""
    '';

    # The tests start local HTTP servers.
    doCheck = false;
    doInstallCheck = true;
    nativeInstallCheckInputs = [ pkgs.versionCheckHook ];
    versionCheckProgram = "${placeholder "out"}/bin/firecrawl-local";
  });
in
pkgs.symlinkJoin {
  pname = "firecrawl-local";
  inherit (source) version;
  paths = [ unwrapped ];
  nativeBuildInputs = [ pkgs.makeWrapper ];
  postBuild = ''
    wrapProgram $out/bin/firecrawl-local \
      --set-default FIRECRAWL_CHROME_PATH ${pkgs.lib.escapeShellArg chromeExecutable}
  '';
  meta = {
    description = "Scrape, crawl, and map the web from your own machine";
    homepage = "https://docs.firecrawl.dev/quickstarts/firecrawl-local";
    license = pkgs.lib.licenses.agpl3Only;
    mainProgram = "firecrawl-local";
  };
}
