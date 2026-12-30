{
  pkgs,
  rustup ? pkgs.rustup,
}:
# Installs the toolchain version given as the argument and makes it rustup's
# default. The default moves only after a complete install, so a default that
# already matches needs no network. rustup's --no-update is no substitute: it
# accepts a toolchain that an interrupted install left without rustc's
# libraries, while a plain install repairs one.
pkgs.writeShellApplication {
  name = "rustup-default";
  runtimeInputs = [ rustup ];
  text = ''
    # rustup fails when no default is set.
    current=$(rustup default 2>/dev/null || true)
    case $current in
      "$1"-*" (default)") exit 0 ;;
    esac
    rustup -q toolchain install --no-self-update --default "$1"
  '';
}
