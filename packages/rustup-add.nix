{
  pkgs,
  rustup ? pkgs.rustup,
}:
# Adds components or targets to every installed rustup toolchain:
# `rustup-add component NAME...` or `rustup-add target NAME...`. rustup has no
# setting for default ones, and answers for one that is already installed
# without the network.
pkgs.writeShellApplication {
  name = "rustup-add";
  runtimeInputs = [ rustup ];
  text = ''
    kind=$1
    shift

    list=$(rustup toolchain list -q)
    # rustup prints this on stdout and exits 0 when there is no toolchain.
    if [ "$list" = "no installed toolchains" ]; then
      exit 0
    fi
    mapfile -t toolchains <<<"$list"

    status=0
    for toolchain in "''${toolchains[@]}"; do
      if ! rustup -q "$kind" add --toolchain "$toolchain" "$@"; then
        echo "rustup-add: could not add every $kind to $toolchain" >&2
        status=1
      fi
    done
    exit "$status"
  '';
}
