/*
  Check interface:

    import ./tests/baloo-exclusions.nix { inherit pkgs self; }

  Asserts that h82's Home Manager activation adds every path of
  my.baloo.excludePaths to Baloo's exclude folders without losing an entry a
  user added by hand.

  Verifies, on every configuration `tests/lib/configurations.nix` yields, by
  running the balooExclusions activation twice against two fixture HOMEs, with
  the script's home directory rewritten to the fixture and no session bus, the
  state of a switch with nobody logged in. Each fixture's baloofilerc already
  excludes, in the [$e] form System Settings writes, $HOME/src/big/ (nested
  under a default path), /mnt/data/ (outside every include folder), and
  $HOME/a\\,b/ (a comma in the name). One fixture indexes $HOME/, the other
  only $HOME/Documents/, under which no default path lies. Reading the raw
  list back with kreadconfig6, not Baloo's pruned `balooctl6 config list`:
  - every default path, ~/orca and the hidden directories included, is an
    entry with a trailing slash. None of them exists in the fixture.
  - the three hand-made entries survive, the comma still escaped.
  - the second run leaves baloofilerc byte-for-byte unchanged.
  - neither run exits non-zero.

  It cannot see a running indexer drop the entries it already holds; confirm
  that on hardware with `balooctl6 status`. Every failure is collected in one
  build.
*/
{ pkgs, self }:
let
  inherit (pkgs.lib) concatMapStringsSep escapeShellArg;

  configurations = import ./lib/configurations.nix { inherit pkgs self; };

  kread = "${pkgs.kdePackages.kconfig}/bin/kreadconfig6";

  defaultPaths = [
    "src"
    "orca"
    ".claude"
    ".codex"
    ".pi"
    ".orca"
    ".config/opencode"
    ".local/share/opencode"
    ".t3"
    ".config/Claude"
    ".config/t3code-v2"
    ".config/t3code-backend-recovery"
  ];

  fixtures = {
    home = "$HOME/";
    documents = "$HOME/Documents/";
  };

  fail = message: ''
    echo ${escapeShellArg message} >&2
    failed=1
  '';

  assertions =
    entry: fixture:
    let
      data = entry.user.home.activation.balooExclusions.data or "";
      userHome = entry.user.home.homeDirectory or "/nonexistent";
      script = pkgs.writeText "${entry.name}-baloo-exclusions.sh" data;
      home = "$TMPDIR/${entry.name}-${fixture}-home";
      env = ''HOME="${home}" XDG_CONFIG_HOME="${home}/.config" XDG_RUNTIME_DIR="${home}/run"'';
      label = "${entry.name}: after balooExclusions activation on the ${fixture} fixture,";
      expectEntry = item: ''
        case ",$raw," in
          *",${item},"*) ;;
          *) ${fail "${label} ${item} is not an exclude folders entry"} ;;
        esac
      '';
    in
    ''
      if [ ! -s ${escapeShellArg script} ]; then
        ${fail "${entry.name}: balooExclusions activation script is missing or empty"}
      else
        mkdir -p "${home}/.config" "${home}/run"
        printf '%s\n' '[General]' 'dbVersion=2' \
          'exclude folders[$e]=$HOME/src/big/,/mnt/data/,$HOME/a\\,b/' \
          ${escapeShellArg "folders[$e]=${fixtures.${fixture}}"} \
          > "${home}/.config/baloofilerc"
        sed "s|${userHome}|${home}|g" ${escapeShellArg script} > "${home}/activation.sh"
        for pass in 1 2; do
          if ! ${env} bash -eu -o pipefail -c 'run() { "$@"; }; . "$1"' _ "${home}/activation.sh" >/dev/null 2>&1; then
            ${fail "${label} run $pass exited non-zero"}
          fi
          cp "${home}/.config/baloofilerc" "${home}/baloofilerc.$pass"
        done
        raw=$(${env} ${kread} --file baloofilerc --group General --key "exclude folders")
        ${concatMapStringsSep "\n" (path: expectEntry "${home}/${path}/") defaultPaths}
        ${expectEntry "${home}/src/big/"}
        ${expectEntry "/mnt/data/"}
        ${expectEntry "${home}/a\\,b/"}
        if ! cmp -s "${home}/baloofilerc.1" "${home}/baloofilerc.2"; then
          ${fail "${label} the second run changed baloofilerc"}
        fi
      fi
    '';
in
pkgs.runCommand "baloo-exclusions-tests"
  {
    nativeBuildInputs = [
      pkgs.diffutils
      pkgs.gnused
    ];
  }
  ''
    ${configurations.guard}
    failed=0
    ${concatMapStringsSep "\n" (
      entry: concatMapStringsSep "\n" (assertions entry) (builtins.attrNames fixtures)
    ) configurations.entries}
    if [ "$failed" -ne 0 ]; then
      exit 1
    fi
    touch $out
  ''
