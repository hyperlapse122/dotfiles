{
  config,
  lib,
  pkgs,
  ...
}:
let
  home = config.home.homeDirectory;
  cfg = config.my.baloo;
  kread = "${pkgs.kdePackages.kconfig}/bin/kreadconfig6";
  kwrite = "${pkgs.kdePackages.kconfig}/bin/kwriteconfig6";
  busctl = "${pkgs.systemd}/bin/busctl";
  # One entry of a KConfig list, in the form kreadconfig6 prints the list.
  listEntry =
    path: lib.replaceStrings [ "\\" "," ] [ "\\\\" "\\," ] (lib.removeSuffix "/" path + "/");
in
{
  # Directories Baloo indexes for nothing: code checkouts, agent worktrees, and
  # agent state. Unlike modules/darwin/spotlight.nix, the hidden directories
  # are listed too. Baloo skips them only while `balooctl6 config show hidden`
  # says no, and the list keeps agent state out if that setting ever flips.
  options.my.baloo.excludePaths = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [
      "${home}/src"
      "${home}/orca"
      "${home}/.claude"
      "${home}/.codex"
      "${home}/.pi"
      "${home}/.orca"
      "${home}/.config/opencode"
      "${home}/.local/share/opencode"
      "${home}/.t3"
      "${home}/.config/Claude"
      "${home}/.config/t3code-v2"
      "${home}/.config/t3code-backend-recovery"
    ];
    example = [ "/home/me/src" ];
    description = ''
      Absolute paths Baloo never indexes. Activation adds the missing ones to
      baloofilerc's exclude folders and leaves every other entry alone, so a
      path dropped here stays excluded until it is removed in System Settings
      > Search > File Search.
    '';
  };

  config = lib.mkIf (cfg.excludePaths != [ ]) {
    # The merge works on the raw list. `balooctl6 config add` would write back
    # Baloo's pruned view of it, which drops a hand-made exclusion nested
    # under another one or outside every include folder. After a change,
    # updateConfig makes the running indexer drop the entries it already
    # holds under the new exclusions; without a session bus it reads the file
    # at its next start.
    home.activation.balooExclusions = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      balooCurrent=$(${kread} --file baloofilerc --group General --key "exclude folders")
      balooList=$balooCurrent
      for balooEntry in ${lib.escapeShellArgs (map listEntry cfg.excludePaths)}; do
        case ",$balooList," in
          *",$balooEntry,"*) ;;
          *) balooList=''${balooList:+$balooList,}$balooEntry ;;
        esac
      done
      if [ "$balooList" != "$balooCurrent" ]; then
        run ${kwrite} --file baloofilerc --group General --key "exclude folders" --type path "$balooList"
        run env XDG_RUNTIME_DIR="''${XDG_RUNTIME_DIR:-/run/user/$(id -u)}" \
          ${busctl} --user call org.kde.baloo / org.kde.baloo.main updateConfig \
          2>/dev/null || true
      fi
      unset balooCurrent balooList balooEntry
    '';
  };
}
