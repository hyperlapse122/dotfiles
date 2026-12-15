{ pkgs }:

let
  inherit (pkgs) lib;
  source = builtins.fromJSON (builtins.readFile ./t3code-release.json);
  system = pkgs.stdenv.hostPlatform.system;
  pin =
    source.platforms.${system}
      or (throw "packages/t3code-release.json pins no t3code-desktop asset for ${system}");

  pname = "t3code-desktop";
  inherit (source) version;

  src = pkgs.fetchurl {
    url = "https://github.com/pingdotgg/t3code/releases/download/v${version}/${pin.asset}";
    inherit (pin) hash;
  };

  appimageContents = pkgs.appimageTools.extract {
    inherit pname version src;
  };

  meta = {
    description = "Desktop GUI for coding agents like Claude Code and Pi";
    homepage = "https://github.com/pingdotgg/t3code";
    license = lib.licenses.mit;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = lib.attrNames source.platforms;
    mainProgram = pname;
  };

  appBundle = import ./t3code-app-bundle.nix;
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

    # The bundle is notarized and signed with T3's Developer ID. Fixup's
    # stripping and shebang patching would change files that signature covers,
    # so fixup is skipped and the bundle is copied byte for byte.
    dontFixup = true;

    installPhase = ''
      runHook preInstall

      mkdir -p $out/Applications
      cp -R "${appBundle}" $out/Applications/

      runHook postInstall
    '';
  }
else
  # The extracted Electron app runs directly, without appimageTools' FHS
  # bubblewrap sandbox. An unprivileged bwrap always creates a user namespace
  # that maps only the current UID, so root-owned host directories such as
  # /home and /run appear owned by the overflow UID 65534. Tools the bundled
  # server starts then see foreign-owned parents and refuse to run, as
  # agent-device 0.22 does for its daemon state directory.
  pkgs.stdenv.mkDerivation {
    inherit
      pname
      version
      meta
      ;

    src = appimageContents;

    nativeBuildInputs = [
      pkgs.autoPatchelfHook
      pkgs.wrapGAppsHook3
    ];

    buildInputs = with pkgs; [
      alsa-lib
      at-spi2-atk
      cairo
      cups
      dbus
      expat
      glib
      gtk3
      libgbm
      libsecret
      libx11
      libxcb
      libxcomposite
      libxdamage
      libxext
      libxfixes
      libxkbcommon
      libxrandr
      nspr
      nss
      pango
      stdenv.cc.cc.lib
    ];

    # Chromium loads these by name at run time, so they go on every RPATH.
    runtimeDependencies = with pkgs; [
      (lib.getLib krb5)
      libGL
      libnotify
      libpulseaudio
      libsecret
      libxcursor
      pciutils
      (lib.getLib systemd)
    ];

    dontWrapGApps = true;

    installPhase = ''
      runHook preInstall

      mkdir -p $out/lib/${pname} $out/bin $out/share/applications $out/share/icons
      cp -r . $out/lib/${pname}
      cd $out/lib/${pname}

      # AppImage-only launcher and host-library copies Nix provides instead,
      # and musl or arm64 prebuilds that autoPatchelfHook cannot resolve.
      rm -r AppRun usr/lib
      rm -r \
        resources/app.asar.unpacked/node_modules/@yuuang/ffi-rs-linux-x64-musl \
        resources/app.asar.unpacked/node_modules/@koromix/koffi-linux-x64/musl_x64 \
        resources/app.asar.unpacked/node_modules/node-pty/prebuilds/linux-arm64

      install -m 444 t3code.desktop $out/share/applications/t3code.desktop
      substituteInPlace $out/share/applications/t3code.desktop \
        --replace-fail 'Exec=AppRun' 'Exec=${pname}'
      cp -r usr/share/icons/* $out/share/icons/

      runHook postInstall
    '';

    # The updater stays off; the version changes only through the flake.
    postFixup = ''
      makeWrapper $out/lib/${pname}/t3code $out/bin/${pname} \
        "''${gappsWrapperArgs[@]}" \
        --set T3CODE_DISABLE_AUTO_UPDATE 1 \
        --set-default SSL_CERT_FILE /etc/ssl/certs/ca-certificates.crt
    '';
  }
