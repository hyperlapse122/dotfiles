{ pkgs }:

let
  inherit (pkgs) lib;
  source = builtins.fromJSON (builtins.readFile ./orca-release.json);
  system = pkgs.stdenv.hostPlatform.system;
  pin =
    source.platforms.${system} or (throw "packages/orca-release.json pins no Orca asset for ${system}");

  # Upstream ships the app as orca-ide on Linux so it never shadows the GNOME
  # Orca screen reader; the same pname on both platforms keeps the macOS
  # parity check from treating it as NixOS-only.
  pname = "orca-ide";
  inherit (source) version;

  src = pkgs.fetchurl {
    url = "https://github.com/stablyai/orca/releases/download/v${version}/${pin.asset}";
    inherit (pin) hash;
  };

  meta = {
    description = "IDE for orchestrating AI coding agents across terminals and worktrees";
    homepage = "https://github.com/stablyai/orca";
    license = lib.licenses.mit;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = lib.attrNames source.platforms;
    mainProgram = if pkgs.stdenv.hostPlatform.isDarwin then "orca" else "orca-ide";
  };
in
if pkgs.stdenv.hostPlatform.isDarwin then
  pkgs.stdenvNoCC.mkDerivation {
    inherit
      pname
      version
      src
      meta
      ;

    nativeBuildInputs = [ pkgs.unzip ];
    sourceRoot = ".";

    # The bundle is notarized and signed with stablyai's Developer ID. Fixup's
    # stripping and shebang patching would change files that signature covers,
    # so fixup is skipped and the bundle is copied byte for byte.
    dontFixup = true;

    installPhase = ''
      runHook preInstall

      mkdir -p $out/Applications $out/bin
      cp -R Orca.app $out/Applications/
      # The bundled CLI resolves the app through its symlink target.
      ln -s $out/Applications/Orca.app/Contents/Resources/bin/orca $out/bin/orca

      runHook postInstall
    '';

    doInstallCheck = true;
    installCheckPhase = ''
      runHook preInstallCheck

      app=$out/Applications/Orca.app
      exe=$(sed -n '/<key>CFBundleExecutable<\/key>/{n;s/.*<string>\(.*\)<\/string>.*/\1/p;}' "$app/Contents/Info.plist")
      [ -n "$exe" ] || { echo "Orca.app has no CFBundleExecutable" >&2; exit 1; }
      unzip -p $src "Orca.app/Contents/MacOS/$exe" | cmp -s - "$app/Contents/MacOS/$exe" \
        || { echo "the Orca main executable differs from the release zip's, so its signature is broken" >&2; exit 1; }
      [ -x "$(readlink -f $out/bin/orca)" ] \
        || { echo "bin/orca does not resolve to the bundled CLI" >&2; exit 1; }

      runHook postInstallCheck
    '';
  }
else
  pkgs.stdenv.mkDerivation {
    inherit
      pname
      version
      src
      meta
      ;

    nativeBuildInputs = [
      pkgs.dpkg
      pkgs.autoPatchelfHook
      pkgs.makeWrapper
      pkgs.file
    ];

    buildInputs = [
      pkgs.alsa-lib
      pkgs.at-spi2-atk
      pkgs.at-spi2-core
      pkgs.atk
      pkgs.cairo
      pkgs.cups
      pkgs.dbus
      pkgs.expat
      pkgs.glib
      pkgs.gtk3
      pkgs.libGL
      pkgs.libdrm
      pkgs.libgbm
      pkgs.libnotify
      pkgs.libpulseaudio
      pkgs.libsecret
      pkgs.libuuid
      pkgs.libxcb
      pkgs.libxkbcommon
      pkgs.nspr
      pkgs.nss
      pkgs.pango
      pkgs.stdenv.cc.cc.lib
      pkgs.systemdLibs
      pkgs.vulkan-loader
      pkgs.libx11
      pkgs.libxcomposite
      pkgs.libxdamage
      pkgs.libxext
      pkgs.libxfixes
      pkgs.libxrandr
      pkgs.libxtst
    ];

    # Chromium dlopens these at runtime rather than linking them.
    appendRunpaths = lib.makeLibraryPath [
      pkgs.libGL
      pkgs.libpulseaudio
    ];

    # Only the musl variant of koffi needs a musl libc, and a glibc host never
    # loads it.
    autoPatchelfIgnoreMissingDeps = [ "libc.musl-x86_64.so.1" ];

    unpackPhase = ''
      runHook preUnpack
      dpkg-deb --fsys-tarfile $src | tar --extract
      runHook postUnpack
    '';

    installPhase = ''
      runHook preInstall

      mkdir -p $out/opt $out/share $out/bin $out/libexec
      cp -r opt/Orca $out/opt/
      cp -r usr/share/* $out/share/

      # Files that must stay byte-for-byte as shipped: static-pie binaries,
      # which a runpath breaks, and orcad-template, which Orca copies to remote
      # hosts and must not tie to this store. Patching runs over everything and
      # these are restored afterwards.
      mkdir -p "$TMPDIR/keep"
      (cd opt/Orca && find . -type f -exec file -0 -- {} + | while IFS= read -r -d "" path && IFS= read -r type; do
        case $path in
          ./resources/orcad-template/*) install -Dm"$(stat -c %a "$path")" "$path" "$TMPDIR/keep/$path" ;;
          *) case $type in
               *'static-pie linked'*) install -Dm755 "$path" "$TMPDIR/keep/$path" ;;
             esac ;;
        esac
      done)

      # The GUI launcher. The CLI must reach the unwrapped binary, because it
      # runs it in Node mode, where the ozone flags are not valid arguments.
      # Orca reaches the Secret Service keyring by running gdbus and
      # secret-tool.
      makeWrapper $out/opt/Orca/orca-ide $out/libexec/orca-ide \
        --prefix XDG_DATA_DIRS : "${pkgs.gsettings-desktop-schemas}/share/gsettings-schemas/${pkgs.gsettings-desktop-schemas.name}" \
        --prefix XDG_DATA_DIRS : "${pkgs.gtk3}/share/gsettings-schemas/${pkgs.gtk3.name}" \
        --suffix PATH : "${
          lib.makeBinPath [
            pkgs.xdg-utils
            pkgs.glib.bin
            pkgs.libsecret
          ]
        }" \
        --add-flags "\''${NIXOS_OZONE_WL:+\''${WAYLAND_DISPLAY:+--ozone-platform-hint=auto --enable-features=WaylandWindowDecorations --enable-wayland-ime=true}}"

      substituteInPlace $out/share/applications/orca-ide.desktop \
        --replace-fail 'Exec=/opt/Orca/orca-ide' "Exec=$out/libexec/orca-ide"

      # The bundled CLI resolves the app through its symlink target, as the
      # deb's own postinst link does.
      ln -s $out/opt/Orca/resources/bin/orca-ide $out/bin/orca-ide

      runHook postInstall
    '';

    dontAutoPatchelf = true;
    postFixup = ''
      autoPatchelf -- "$out"
      (cd "$TMPDIR/keep" && find . -type f -print0 | while IFS= read -r -d "" file; do
        install -Dm"$(stat -c %a "$file")" "$file" "$out/opt/Orca/$file"
      done)
    '';

    doInstallCheck = true;
    installCheckPhase = ''
      runHook preInstallCheck

      fail() { echo "orca-ide: $*" >&2; exit 1; }
      orca=$out/opt/Orca

      # Run each local helper far enough to prove it loads. The exit status alone
      # cannot tell: orca-provider-exec execs its arguments and may itself exit
      # 127. A missing library or interpreter is recognized by the loader's or
      # timeout's message instead, and a broken binary by a signal (status 128
      # or more); 124 is the timeout of a helper that waits for input.
      for bin in resources/bin/orca-sidecar resources/bin/orca-provider-exec \
        resources/bin/journal-file-lock resources/bin/orca-wayland-clipboard \
        resources/ripgrep/linux-x64/rg; do
        [ -x "$orca/$bin" ] || fail "$bin is missing"
        status=0
        err=$(timeout 5 "$orca/$bin" --version </dev/null 2>&1 >/dev/null) || status=$?
        if [ "$status" -ge 128 ] && [ "$status" -ne 124 ]; then
          fail "the bundled $bin does not run (status $status)"
        fi
        case $err in
          *'error while loading shared libraries'* | *'failed to run command'* | *'cannot execute'*)
            fail "the bundled $bin does not load: $err" ;;
        esac
      done
      ELECTRON_RUN_AS_NODE=1 "$orca/orca-ide" -e 'process.exit(0)' \
        || fail "the Electron binary does not run in Node mode"

      mkdir -p "$TMPDIR/shipped"
      dpkg-deb --fsys-tarfile $src | tar --extract -C "$TMPDIR/shipped" ./opt/Orca/resources/orcad-template
      diff -r "$TMPDIR/shipped/opt/Orca/resources/orcad-template" "$orca/resources/orcad-template" >/dev/null \
        || fail "orcad-template differs from the deb, so remote hosts would get patched binaries"
      # Orca reads this marker to treat a dpkg-less install as externally managed
      # and never self-updates it.
      [ "$(cat "$orca/resources/package-type")" = deb ] || fail "the deb package-type marker changed"
      [ ! -e $out/bin/orca ] || fail "bin/orca would shadow the GNOME Orca screen reader"
      [ "$(readlink -f $out/bin/orca-ide)" = "$orca/resources/bin/orca-ide" ] \
        || fail "bin/orca-ide does not resolve to the bundled CLI"

      runHook postInstallCheck
    '';
  }
