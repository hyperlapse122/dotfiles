{
  config,
  lib,
  pkgs,
  ...
}:
let
  home = config.my.user.home;
  cfg = config.my.spotlight;
  tool = lib.getExe (import ../../packages/macos-spotlight-exclusions.nix { inherit pkgs; });
in
{
  # Directories Spotlight indexes for nothing. A directory whose name starts
  # with a dot is already out of the index, so ~/.claude, ~/.t3, ~/.pi,
  # ~/.orca, and the other agent state directories need no entry: measured on
  # macOS 27, a file created in a fresh hidden directory under ~ never reaches
  # the index, while the same file one level down in a visible directory does.
  # These paths are visible, agent-owned, and measurably indexed.
  options.my.spotlight.excludePaths = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [
      "${home}/src"
      "${home}/orca"
      "${home}/Library/Application Support/Claude"
      "${home}/Library/Application Support/Codex"
      "${home}/Library/Application Support/orca"
      "${home}/Library/Application Support/t3code-v2"
    ];
    example = [ "/Users/me/src" ];
    description = ''
      Absolute paths this Mac keeps out of Spotlight's index. Activation adds
      the missing ones to the boot volume's Search Privacy list and leaves
      every other entry alone, so a path dropped here stays excluded until it
      is removed in System Settings > Spotlight > Search Privacy.
    '';
  };

  config = lib.mkIf (cfg.excludePaths != [ ]) {
    # Order 780 runs after the Xcode and App Store steps (500 and 750) and
    # before Home Manager's activation (default, 1000), while still root, so a
    # restart of mds overlaps the rest of the switch.
    system.activationScripts.postActivation.text = lib.mkOrder 780 ''
      ${tool} ${lib.escapeShellArgs cfg.excludePaths}
    '';
  };
}
