/*
  Check interface:

    import ./tests/kde-power.nix { inherit pkgs self; }

  Asserts that Plasma neither dims nor turns off the screen, never suspends or
  hibernates by itself, and never locks itself, on every configuration
  `tests/lib/configurations.nix` yields, production and bootstrap alike.

  Reads the materialised /etc/xdg/powerdevilrc and /etc/xdg/kscreenlockerrc
  through kreadconfig6 with an empty HOME and XDG_CONFIG_DIRS pointing at them,
  so the values are the ones PowerDevil and KScreenLocker resolve, not the text
  the module writes. KConfig nests a group only in the `[AC][Display]` form; a
  `[AC/Display]` header names an unrelated top-level group, and the read below
  falls through to `UNSET`.

  Verifies, per configuration:
  - [AC][SuspendAndShutdown] AutoSuspendAction is 0 (no action). PowerDevil's
    own default on a machine that can suspend is to sleep after 15 minutes.
  - [AC][Display] TurnOffDisplayWhenIdle is false. PowerDevil's default turns
    the screen off after 10 minutes, and while it is false the screen also
    stays on behind the lock screen.
  - [AC][Display] DimDisplayWhenIdle is false.
  - [Daemon] Autolock in kscreenlockerrc is false. KScreenLocker's own default
    is true, with a five-minute lock timeout.

  It cannot see whether a running session stays awake or unlocked; confirm that
  on hardware. Every failure is collected in one build.
*/
{ pkgs, self }:
let
  inherit (pkgs) lib;

  configurations = import ./lib/configurations.nix { inherit pkgs self; };

  etcFile = import ./lib/etc-file.nix { inherit lib; };

  esc = value: lib.escapeShellArg (toString value);

  kread = "${pkgs.kdePackages.kconfig}/bin/kreadconfig6";

  expected = [
    {
      file = "powerdevilrc";
      group = [
        "AC"
        "SuspendAndShutdown"
      ];
      key = "AutoSuspendAction";
      value = "0";
    }
    {
      file = "powerdevilrc";
      group = [
        "AC"
        "Display"
      ];
      key = "TurnOffDisplayWhenIdle";
      value = "false";
    }
    {
      file = "powerdevilrc";
      group = [
        "AC"
        "Display"
      ];
      key = "DimDisplayWhenIdle";
      value = "false";
    }
    {
      file = "kscreenlockerrc";
      group = [ "Daemon" ];
      key = "Autolock";
      value = "false";
    }
  ];

  files = lib.unique (map (e: e.file) expected);

  groupArgs = group: lib.concatMapStrings (g: " --group ${esc g}") group;

  checkHost =
    entry:
    let
      inherit (entry) name;
      resolved = map (file: {
        inherit file;
        source = etcFile entry.config "xdg/${file}";
      }) files;
      missing = lib.filter (f: f.source == null) resolved;
    in
    if missing != [ ] then
      lib.concatMapStrings (f: ''
        echo ${esc "${name}: the built system declares no /etc/xdg/${f.file}"} >&2
        failed=1
      '') missing
    else
      ''
        xdg=$(mktemp -d)
        ${lib.concatMapStrings (f: ''ln -s ${esc f.source} "$xdg/${f.file}"'' + "\n") resolved}
        ${lib.concatMapStrings (e: ''
          actual=$(HOME="$TMPDIR/home" XDG_CONFIG_HOME="$TMPDIR/home/.config" XDG_CONFIG_DIRS="$xdg" \
            ${kread} --file ${esc e.file}${groupArgs e.group} --key ${esc e.key} --default UNSET)
          if [ "$actual" != ${esc e.value} ]; then
            echo ${esc "${name}: [${lib.concatStringsSep "][" e.group}] ${e.key} in ${e.file} resolves to"} "'$actual'," ${esc "expected ${e.value}"} >&2
            failed=1
          fi
        '') expected}
      '';
in
pkgs.runCommand "kde-power-tests" { LANG = "C.UTF-8"; } ''
  ${configurations.guard}
  failed=0
  mkdir -p "$TMPDIR/home/.config"

  ${lib.concatMapStringsSep "\n" checkHost configurations.entries}

  if [ "$failed" != 0 ]; then
    exit 1
  fi
  touch $out
''
