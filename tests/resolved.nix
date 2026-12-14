/*
  Check interface:

    import ./tests/resolved.nix { inherit pkgs self; }

  Asserts that the split-DNS setup reaches every configuration that enables
  `services.resolved.enable` as built output, and that no other configuration
  carries it. Every assertion reads the materialised /etc tree rather than the
  options it derives from: enabling services.resolved sets
  networking.networkmanager.dns unconditionally, so an assertion on that
  option would fold to a constant.

  Verifies, on every configuration with the trait on (each production
  configuration re-evaluated with it forced on when no production
  configuration enables it):
  - NetworkManager.conf renders dns=systemd-resolved, and /etc/resolv.conf is
    the link to resolved's stub file.
  - sysinit.target wants a systemd-resolved.service whose ExecStart runs
    systemd-resolved. An existence test would pass for a unit NixOS masked to
    /dev/null, so the assertion reads the unit's content.
  - resolved.conf renders LLMNR=false, since resolved otherwise sends LLMNR
    queries that these hosts never sent under resolvconf.
  - resolved.conf renders Cache=no-negative, since a cached NXDOMAIN hides a
    newly created record for up to the zone's SOA minimum TTL.

  Verifies, on every configuration with the trait off:
  - none of the items above are present. These negatives pass trivially when
    the trait is off everywhere, which is why they only run beside the
    positives above, and the helper fails the check when the positive branch
    holds no production configuration with the trait on.

  Verifies, on every bootstrap configuration:
  - the trait is off, so an installer keeps its resolvconf DNS.

  It cannot see what resolved does at runtime; confirm that on hardware.
  Every failure is collected in one build.
*/
{ pkgs, self }:
let
  inherit (pkgs) lib;
  inherit (lib) concatStringsSep concatMapStringsSep escapeShellArg;

  configurations = import ./lib/configurations.nix { inherit pkgs self; };
  resolved = configurations.withTrait "services.resolved.enable" (
    config: config.services.resolved.enable
  );

  esc = value: escapeShellArg (toString value);

  stubResolvConf = "/run/systemd/resolve/stub-resolv.conf";

  fail = message: ''
    echo ${esc message} >&2
    failed=1
  '';

  # `present` true asserts the test holds, false asserts it does not.
  expect =
    present: test: message:
    if present then
      ''
        if ! ${test}; then
          ${fail message}
        fi
      ''
    else
      ''
        if ${test}; then
          ${fail message}
        fi
      '';

  hostAssertions =
    enabled: entry:
    let
      hostName = entry.name;
      etc = "${entry.config.system.build.etc}/etc";
      state = if enabled then "lacks" else "unexpectedly carries";
    in
    concatStringsSep "\n" [
      (expect enabled "grep -Fxq dns=systemd-resolved ${esc "${etc}/NetworkManager/NetworkManager.conf"}"
        "${hostName}: NetworkManager.conf ${state} dns=systemd-resolved"
      )
      (expect enabled "[ \"$(readlink ${esc "${etc}/resolv.conf"})\" = ${esc stubResolvConf} ]"
        "${hostName}: /etc/resolv.conf ${state} the link to ${stubResolvConf}"
      )
      (expect enabled
        "grep -qs '^ExecStart=.*/lib/systemd/systemd-resolved$' ${esc "${etc}/systemd/system/sysinit.target.wants/systemd-resolved.service"}"
        "${hostName}: sysinit.target ${state} a want on a systemd-resolved.service that runs systemd-resolved"
      )
      (expect enabled "grep -Fxqs LLMNR=false ${esc "${etc}/systemd/resolved.conf"}"
        "${hostName}: resolved.conf ${state} LLMNR=false"
      )
      (expect enabled "grep -Fxqs Cache=no-negative ${esc "${etc}/systemd/resolved.conf"}"
        "${hostName}: resolved.conf ${state} Cache=no-negative"
      )
    ];
in
pkgs.runCommand "resolved-tests" { } ''
  set -x
  ${configurations.guard}
  ${resolved.guard}
  failed=0
  # The profile enables resolved only outside bootstrap. The split above
  # follows the trait, so a default widened to bootstrap would only move those
  # outputs to the positive side; pin the clause here.
  ${lib.concatMapStrings (
    entry:
    lib.optionalString entry.config.services.resolved.enable (
      fail "${entry.name}: a bootstrap output enables services.resolved.enable"
    )
  ) configurations.bootstraps}

  ${concatMapStringsSep "\n" (hostAssertions true) resolved.enabled}
  ${concatMapStringsSep "\n" (hostAssertions false) resolved.disabled}

  if [ "$failed" != 0 ]; then
    exit 1
  fi
  touch $out
''
