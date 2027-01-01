/*
  Check interface:

    import ./tests/minikube-autostart.nix { inherit pkgs self; }

  Asserts that every NixOS configuration with `my.minikube.enable` starts a
  minikube cluster from h82's user manager, and that nothing else
  does:

  - The materialized /etc/systemd/user tree carries minikube.service as a
    Type=exec unit that stays active after a successful start, runs only in
    the configured account's manager, starts and stops minikube, carries the
    MINIKUBE_* settings and the Docker CLI on its PATH, and is wanted by
    graphical-session.target. Type=exec keeps a slow first start from holding login.
  - The login environment (set-environment and pam/environment) carries the
    same MINIKUBE_* settings, so a hand-run `minikube start` matches the unit.

  With the trait off, on every bootstrap output, and on a production output
  re-evaluated with `my.docker.enable` forced off, none of the unit, its
  wants link, or the MINIKUBE_* settings exist.

  A disabled or retargeted /etc entry is read as absent, and every lookup
  carries an `or` fallback, so a mutation fails in the builder rather than
  during evaluation. The builder collects every failure before it exits.
*/
{
  pkgs,
  self,
}:
let
  inherit (pkgs) lib;

  configurations = import ./lib/configurations.nix { inherit pkgs self; };
  # Each output is judged by its own trait, so a host may opt out. Every
  # bootstrap output is asserted off on its own, so a default that drops its
  # bootstrap clause fails even though the trait split would then call those
  # outputs enabled.
  minikube = configurations.withTrait "my.minikube.enable" (config: config.my.minikube.enable);

  # One production output re-evaluated with an option forced off: forcing the
  # trait off covers a production output on the negative side, and forcing
  # Docker off proves the profile default follows the Docker trait. Both rules
  # live in the shared profile, so one host proves each.
  forcedOff =
    option: map (configurations.withTraitForcedOff option) (lib.take 1 configurations.production);

  expectedVariables = {
    MINIKUBE_PROFILE = "minikube";
    MINIKUBE_DRIVER = "docker";
    MINIKUBE_CONTAINER_RUNTIME = "containerd";
  };

  esc = value: lib.escapeShellArg (toString value);

  fail = message: ''
    echo ${esc message} >&2
    failed=1
  '';

  # A disabled or retargeted /etc entry is not materialised at its path.
  etcSource =
    config: path:
    let
      entry = config.environment.etc.${path} or null;
    in
    if entry == null || !(entry.enable or true) || (entry.target or path) != path then
      ""
    else
      entry.source;

  etcTrees = config: {
    userUnits = etcSource config "systemd/user";
    setEnvironment = etcSource config "set-environment";
    pamEnvironment = etcSource config "pam/environment";
  };

  assertEnabled =
    entry:
    let
      inherit (entry) config name;
      inherit (etcTrees config)
        userUnits
        setEnvironment
        pamEnvironment
        ;
      dockerBin = "${config.virtualisation.docker.package or "missing-docker"}/bin";
      user = config.my.user.name;
    in
    ''
      service=${esc "${userUnits}/minikube.service"}
      ${lib.concatMapStrings
        (line: ''
          if ! grep -qx ${esc line} "$service"; then
            ${fail "${name}: minikube.service is missing, masked, or lacks ${line}"}
          fi
        '')
        [
          "Type=exec"
          "RemainAfterExit=true"
          "ConditionUser=${user}"
          "PartOf=graphical-session.target"
        ]
      }
      if ! grep -qx 'ExecStart=/nix/store/[^ ]*-minikube-[^ ]*/bin/minikube start' "$service"; then
        ${fail "${name}: minikube.service does not run minikube start"}
      fi
      if ! grep -qx 'ExecStop=/nix/store/[^ ]*-minikube-[^ ]*/bin/minikube stop' "$service"; then
        ${fail "${name}: minikube.service does not stop minikube"}
      fi
      if ! grep -q ${esc "^Environment=\"PATH=${dockerBin}:"} "$service"; then
        ${fail "${name}: minikube.service's PATH does not start with the Docker CLI"}
      fi
      ${lib.concatStrings (
        lib.mapAttrsToList (variable: value: ''
          if ! grep -qx ${esc "Environment=\"${variable}=${value}\""} "$service"; then
            ${fail "${name}: minikube.service lacks ${variable}=${value}"}
          fi
          if ! grep -qx ${esc "export ${variable}=\"${value}\""} ${esc setEnvironment}; then
            ${fail "${name}: set-environment lacks ${variable}=${value}"}
          fi
          if ! grep -Eqx ${esc "${variable}[[:space:]]+DEFAULT=\"${value}\""} ${esc pamEnvironment}; then
            ${fail "${name}: pam/environment lacks ${variable}=${value}"}
          fi
        '') expectedVariables
      )}
      wanted=${esc "${userUnits}/graphical-session.target.wants/minikube.service"}
      if [ "$(readlink "$wanted")" != ../minikube.service ]; then
        ${fail "${name}: graphical-session.target does not want minikube.service"}
      fi
      if [ -L ${esc "${userUnits}/default.target.wants/minikube.service"} ]; then
        ${fail "${name}: default.target wants minikube before graphical login"}
      fi
    '';

  assertDisabled =
    entry:
    let
      inherit (entry) config name;
      inherit (etcTrees config)
        userUnits
        setEnvironment
        pamEnvironment
        ;
    in
    ''
      if [ -e ${esc "${userUnits}/minikube.service"} ] || [ -L ${esc "${userUnits}/graphical-session.target.wants/minikube.service"} ] || [ -L ${esc "${userUnits}/default.target.wants/minikube.service"} ]; then
        ${fail "${name}: minikube is off but a minikube user unit exists"}
      fi
      if grep -qs MINIKUBE_ ${esc setEnvironment} ${esc pamEnvironment}; then
        ${fail "${name}: minikube is off but the login environment carries MINIKUBE_ settings"}
      fi
    '';

in
pkgs.runCommand "minikube-autostart-tests" { } ''
  ${configurations.guard}
  ${minikube.guard}
  failed=0

  ${lib.concatMapStringsSep "\n" assertEnabled minikube.enabled}
  ${lib.concatMapStringsSep "\n" assertDisabled (
    lib.filter (entry: !entry.bootstrap) minikube.disabled
    ++ configurations.bootstraps
    ++ forcedOff "my.minikube.enable"
    ++ forcedOff "my.docker.enable"
  )}

  if [ "$failed" != 0 ]; then
    exit 1
  fi
  touch $out
''
