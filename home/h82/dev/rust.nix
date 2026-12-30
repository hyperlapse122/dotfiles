{
  config,
  lib,
  pkgs,
  ...
}:
let
  merger = "${
    (import ../../../packages/agent-tools.nix { inherit pkgs; }).agentSettings
  }/bin/agent-settings";

  isDarwin = config.my.kind == "darwin";

  androidTargets = [
    "aarch64-linux-android"
    "armv7-linux-androideabi"
    "i686-linux-android"
    "x86_64-linux-android"
  ];
  # Devices and Apple silicon simulators.
  iosTargets = [
    "aarch64-apple-ios"
    "aarch64-apple-ios-sim"
  ];

  rustupTargets = lib.getExe (import ../../../packages/rustup-targets.nix { inherit pkgs; });

  # Cargo and the user both write under ~/.cargo/ and may maintain registries,
  # aliases, or build flags in ~/.cargo/config.toml, so activation merges the
  # managed keys into the existing file. The active Home Manager profile
  # symlink gives GUI tools and non-login services
  # an absolute path without embedding a transient store hash that rollbacks or
  # garbage collection could invalidate.
  declared = pkgs.writeText "cargo-declared-settings.json" (
    builtins.toJSON {
      setPaths = [
        {
          path = [
            "build"
            "rustc-wrapper"
          ];
          value = "${config.home.profileDirectory}/bin/sccache";
        }
      ]
      # The Nix GCC on PATH cannot link libiconv from the macOS SDK, nor build
      # for iOS.
      ++ lib.optionals isDarwin (
        map (target: {
          path = [
            "target"
            target
            "linker"
          ];
          value = "/usr/bin/clang";
        }) ([ "aarch64-apple-darwin" ] ++ iosTargets)
      );
    }
  );
in
{
  # rustup honours each project's rust-toolchain.toml; the toolchains it
  # downloads are dynamically linked and run through nix-ld. The first
  # toolchain is a one-time `rustup default stable`.
  home.packages = [
    pkgs.rustup
    pkgs.sccache
  ];

  # `cargo install` puts binaries here; the Nix rustup does not add it itself.
  home.sessionPath = [ "${config.home.homeDirectory}/.cargo/bin" ];

  # Ordered after installPackages as on the agent settings merges: a
  # refusal must fail the rebuild loudly without stranding linkGeneration or
  # installPackages behind it.
  home.activation.cargoSettings = lib.hm.dag.entryAfter [ "installPackages" ] ''
    if [[ ! -v DRY_RUN ]]; then
      ${merger} \
        --format toml \
        --label Cargo \
        --settings ${config.home.homeDirectory}/.cargo/config.toml \
        --declared ${declared}
    fi
  '';

  # A toolchain installed after a switch gets the targets at the next one.
  # Downloading them must not fail a switch or a boot without a network, nor
  # outlast the five minutes systemd gives Home Manager on NixOS.
  home.activation.rustTargets = lib.hm.dag.entryAfter [ "installPackages" ] ''
    if [[ -v DRY_RUN ]]; then
      echo "Adding the mobile Rust targets"
    elif ! ${pkgs.coreutils}/bin/timeout 180 ${rustupTargets} ${
      lib.escapeShellArgs (androidTargets ++ lib.optionals isDarwin iosTargets)
    }; then
      echo "rustTargets: some Rust targets are missing; the next switch tries again" >&2
    fi
  '';
}
