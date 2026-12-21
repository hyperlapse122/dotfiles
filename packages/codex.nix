{ pkgs }:

let
  inherit (pkgs) lib stdenv;
  release = builtins.fromJSON (builtins.readFile ./codex-release.json);
  platform = release.platforms.${stdenv.hostPlatform.system};
in
pkgs.stdenvNoCC.mkDerivation {
  pname = "codex";
  inherit (release) version;

  src = pkgs.fetchurl {
    url = "https://github.com/openai/codex/releases/download/rust-v${release.version}/${platform.asset}";
    inherit (platform) hash;
  };

  sourceRoot = ".";
  dontFixup = true;
  nativeBuildInputs = [
    pkgs.makeWrapper
    pkgs.installShellFiles
    pkgs.writableTmpDirAsHomeHook
  ]
  ++ lib.optional stdenv.hostPlatform.isLinux pkgs.patchelf;

  installPhase = ''
    runHook preInstall
    package="$out/libexec/codex"
    mkdir -p "$package"
    cp -R bin codex-package.json codex-path codex-resources "$package/"
    ${lib.optionalString stdenv.hostPlatform.isLinux ''
      patchelf --set-interpreter "${stdenv.cc.bintools.dynamicLinker}" \
        "$package/codex-resources/voice/bin/codex-voice-host"
    ''}
    makeWrapper "$package/bin/codex" "$out/bin/codex" \
      --add-flags "--disable daemon_auto_start --disable in_app_updates"
    installShellCompletion --cmd codex \
      --bash <("$out/bin/codex" completion bash) \
      --fish <("$out/bin/codex" completion fish) \
      --zsh <("$out/bin/codex" completion zsh)
    runHook postInstall
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    "$out/bin/codex" --version | grep -Fx "codex-cli $version"
    "$out/libexec/codex/bin/codex-code-mode-host" --help >/dev/null
    "$out/libexec/codex/bin/codex-exec-server" --help >/dev/null
    runHook postInstallCheck
  '';

  meta = {
    description = "OpenAI Codex CLI";
    homepage = "https://github.com/openai/codex";
    license = lib.licenses.asl20;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = builtins.attrNames release.platforms;
    mainProgram = "codex";
  };
}
