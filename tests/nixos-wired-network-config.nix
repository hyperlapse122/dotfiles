/*
  Check interface:

    import ./tests/nixos-wired-network-config.nix { inherit pkgs self; }

  Asserts that the wired network trait reaches NixOS configurations as the
  materialised NetworkManager-ensure-profiles unit that renders the
  wired-static profile from sops-nix secrets, reading the built unit and the
  keyfile it installs rather than the options they derive from.

  Verifies, on every production configuration with my.wiredNetwork.enable:
  - the unit's script installs a wired-static keyfile: an ethernet profile
    bound to $WIRED_MAC, with manual IPv4 from $WIRED_IPV4_ADDRESS,
    $WIRED_IPV4_ROUTER, and $WIRED_DNS, and IPv6 off.
  - the unit loads the rendered sops template that defines those variables,
    and it starts after sops-install-secrets.service.

  Verifies, on every bootstrap configuration and on every production
  configuration with the trait off (forced off when no production
  configuration leaves it off):
  - no wired-static keyfile is installed. The bootstrap outputs enable the
    trait through the host file, so the module's bootstrap gate is what
    keeps them on DHCP.

  Verifies by evaluation:
  - the trait defaults to off, so a host that does not set it gets no profile.
  - a production configuration with the trait on and no encrypted file fails
    with the assertion that names the missing file.

  The positive branch fails when no production configuration enables the
  trait. It cannot see whether NetworkManager applies the profile; confirm
  that on hardware. Every failure is collected in one build.
*/
{ pkgs, self }:
let
  inherit (pkgs) lib;
  inherit (lib) concatMapStringsSep escapeShellArg;

  configurations = import ./lib/configurations.nix { inherit pkgs self; };

  unitName = "NetworkManager-ensure-profiles.service";
  missingFileMessage = "my.wiredNetwork.enable needs secrets/hosts/";

  esc = value: escapeShellArg (toString value);

  fail = message: ''
    echo ${esc message} >&2
    failed=1
  '';

  enabled = builtins.filter (entry: entry.config.my.wiredNetwork.enable) configurations.production;
  disabledProduction = builtins.filter (
    entry: !entry.config.my.wiredNetwork.enable
  ) configurations.production;
  disabled =
    if disabledProduction != [ ] then
      disabledProduction
    else
      map (configurations.withTraitForcedOff "my.wiredNetwork.enable") configurations.production;

  systemUnits = entry: "${entry.config.system.build.etc}/etc/systemd/system";

  # The unit's ExecStart is a script that copies each declared keyfile from
  # the store, so the keyfile is found by following the script's store paths.
  profileScript = entry: ''
    unit=${esc "${systemUnits entry}/${unitName}"}
    script=$(sed -n 's/^ExecStart=\([^ ]*\).*/\1/p' "$unit" 2>/dev/null)
    keyfile=
    if [ -n "$script" ]; then
      for path in $(grep -o '/nix/store/[^ "]*-wired-static' "$script" | sort -u); do
        keyfile=$path
      done
    fi
  '';

  expectedLines = [
    "id=wired-static"
    "type=ethernet"
    "mac-address=$WIRED_MAC"
    "method=manual"
    "address1=$WIRED_IPV4_ADDRESS,$WIRED_IPV4_ROUTER"
    "dns=$WIRED_DNS"
    "method=disabled"
  ];

  present = entry: ''
    ${profileScript entry}
    if [ -z "$keyfile" ]; then
      ${fail "${entry.name}: ${unitName} installs no wired-static keyfile"}
    else
      ${concatMapStringsSep "
" (line: ''
        if ! grep -Fxq ${esc line} "$keyfile"; then
          ${fail "${entry.name}: the wired-static keyfile lacks ${line}"}
        fi
      '') expectedLines}
    fi
    env_file=$(sed -n 's/^EnvironmentFile=//p' "$unit" | grep -F wired-network.env || true)
    if [ -z "$env_file" ]; then
      ${fail "${entry.name}: ${unitName} does not load the wired-network.env sops template"}
    fi
    if ! grep -Eq '^After=.*sops-install-secrets\.service' "$unit"; then
      ${fail "${entry.name}: ${unitName} does not start after sops-install-secrets.service"}
    fi
  '';

  absent = entry: ''
    ${profileScript entry}
    if [ -n "$keyfile" ]; then
      ${fail "${entry.name}: a wired-static keyfile is installed although the output must stay on DHCP"}
    fi
  '';

  # Evaluation-only facts, rendered as failures inside the builder.
  defaultOff = lib.all (
    entry: !self.nixosConfigurations.${entry.name}.options.my.wiredNetwork.enable.default
  ) configurations.entries;

  withoutFile =
    entry:
    self.nixosConfigurations.${entry.name}.extendModules {
      modules = [
        {
          my.wiredNetwork.enable = lib.mkForce true;
          my.wiredNetwork.file = lib.mkForce null;
        }
      ];
    };
  missingFileAsserted =
    entry:
    lib.any (
      assertion: !assertion.assertion && lib.hasInfix missingFileMessage assertion.message
    ) (withoutFile entry).config.assertions;
in
pkgs.runCommand "nixos-wired-network-config-tests" { } ''
  set -x
  ${configurations.guard}
  failed=0

  ${lib.optionalString (enabled == [ ]) (
    fail "no production configuration enables my.wiredNetwork.enable"
  )}
  ${lib.optionalString (!defaultOff) (fail "my.wiredNetwork.enable no longer defaults to off")}
  ${concatMapStringsSep "\n" (
    entry:
    lib.optionalString (!missingFileAsserted entry) (
      fail "${entry.name}: the trait without an encrypted file does not fail the missing-file assertion"
    )
  ) configurations.production}

  ${concatMapStringsSep "\n" present enabled}
  ${concatMapStringsSep "\n" absent (configurations.bootstraps ++ disabled)}

  if [ "$failed" != 0 ]; then
    exit 1
  fi
  touch $out
''
