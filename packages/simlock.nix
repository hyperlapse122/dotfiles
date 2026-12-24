{ pkgs }:

let
  npmRelease = import ./npm-release-package.nix {
    inherit pkgs;
    pname = "simlock";
    release = ./simlock-release.json;
    lockDirectory = ./simlock;
  };
in
pkgs.buildNpmPackage (
  npmRelease.attrs
  // {
    # simlock needs Node 22.13 or newer.
    nodejs = pkgs.nodejs_24;
    patches = [ ./simlock-agent-token.patch ];

    doInstallCheck = true;
    nativeInstallCheckInputs = [ pkgs.versionCheckHook ];
    versionCheckProgramArg = "--version";

    meta = {
      description = "Leases iOS Simulators and Android Emulators to coding agents";
      homepage = "https://github.com/callstackincubator/simlock";
      license = pkgs.lib.licenses.mit;
      platforms = [
        "x86_64-linux"
        "aarch64-darwin"
      ];
      mainProgram = "simlock";
    };
  }
)
