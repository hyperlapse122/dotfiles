{ pkgs }:

let
  npmRelease = import ./npm-release-package.nix {
    inherit pkgs;
    pname = "agent-device";
    release = ./agent-device-release.json;
    lockDirectory = ./agent-device;
    noDependencies = true;
  };
in
pkgs.buildNpmPackage (
  finalAttrs:
  npmRelease.attrs
  // {
    # agent-device needs Node 22.12 or newer.
    nodejs = pkgs.nodejs_24;

    # npmInstallHook copies node_modules, which npm leaves out when it is empty.
    preInstall = "mkdir -p node_modules";

    doInstallCheck = true;
    nativeInstallCheckInputs = [ pkgs.versionCheckHook ];
    versionCheckProgramArg = "--version";

    # simlock reads the package.json beside the program it is given and refuses
    # a program without one, so callers pass this file rather than bin/.
    passthru.script = "${finalAttrs.finalPackage}/lib/node_modules/agent-device/bin/agent-device.mjs";

    meta = {
      description = "Drives iOS and Android devices for coding agents";
      homepage = "https://github.com/callstack/agent-device";
      license = pkgs.lib.licenses.mit;
      platforms = [
        "x86_64-linux"
        "aarch64-darwin"
      ];
      mainProgram = "agent-device";
    };
  }
)
