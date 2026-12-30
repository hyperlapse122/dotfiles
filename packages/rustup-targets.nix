{
  pkgs,
  rustup ? pkgs.rustup,
}:
# Adds the targets given as arguments to every installed rustup toolchain.
# rustup has no setting for default targets, and answers for a target that is
# already installed without the network.
pkgs.writeShellApplication {
  name = "rustup-targets";
  runtimeInputs = [ rustup ];
  text = ''
    list=$(rustup toolchain list -q)
    # rustup prints this on stdout and exits 0 when there is no toolchain.
    if [ "$list" = "no installed toolchains" ]; then
      exit 0
    fi
    mapfile -t toolchains <<<"$list"

    status=0
    for toolchain in "''${toolchains[@]}"; do
      if ! rustup -q target add --toolchain "$toolchain" "$@"; then
        echo "rustup-targets: could not add every target to $toolchain" >&2
        status=1
      fi
    done
    exit "$status"
  '';
}
