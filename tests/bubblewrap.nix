/*
  Check interface:

    import ./tests/bubblewrap.nix { inherit pkgs self; }

  Asserts that every built NixOS configuration exposes an executable
  system path bin/bwrap and renders one /usr/bin/bwrap tmpfiles link whose
  target resolves to the same executable. The check reads built outputs and
  never creates a namespace inside the Nix build sandbox.
*/
{ pkgs, self }:
let
  inherit (pkgs.lib) concatMapStrings escapeShellArg;

  esc = value: escapeShellArg (toString value);

  configurations = import ./lib/configurations.nix { inherit pkgs self; };

  checkHost =
    entry:
    let
      inherit (entry) config name;
      bwrap = "${config.system.path}/bin/bwrap";
      tmpfiles = "${config.system.build.etc}/etc/tmpfiles.d/00-nixos.conf";
    in
    ''
      host=${esc name}
      if [ ! -x ${esc bwrap} ]; then
        echo "$host: system path lacks an executable bin/bwrap" >&2
        failed=1
      fi
      if [ ! -f ${esc tmpfiles} ]; then
        echo "$host: built /etc lacks tmpfiles.d/00-nixos.conf" >&2
        failed=1
      else
        target=$(awk '$1 == "L+" && $2 == "/usr/bin/bwrap" { print $NF }' ${esc tmpfiles})
        case $target in
          /nix/store/*/bin/bwrap)
            system_bwrap=$(readlink -f ${esc bwrap})
            target_bwrap=$(readlink -f "$target")
            if [ ! -x "$target_bwrap" ]; then
              echo "$host: /usr/bin/bwrap target $target_bwrap is not executable" >&2
              failed=1
            elif [ "$system_bwrap" != "$target_bwrap" ]; then
              echo "$host: system bwrap $system_bwrap and /usr/bin/bwrap target $target_bwrap differ" >&2
              failed=1
            fi
            ;;
          *)
            echo "$host: tmpfiles.d/00-nixos.conf has no /usr/bin/bwrap L+ target (got '$target')" >&2
            failed=1
            ;;
        esac
      fi
    '';
in
pkgs.runCommand "bubblewrap-tests"
  {
    nativeBuildInputs = [
      pkgs.coreutils
      pkgs.gawk
    ];
  }
  ''
    ${configurations.guard}
    failed=0
    ${concatMapStrings checkHost configurations.entries}
    if [ "$failed" != 0 ]; then
      exit 1
    fi
    touch $out
  ''
