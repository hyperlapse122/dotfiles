/*
  Check interface:

    import ./tests/docker-engine.nix { inherit pkgs self; }

  Asserts, on every configuration `tests/lib/configurations.nix` yields, that
  the materialized system runs the rootful Docker Engine with the user in the
  docker group, that no Podman or DOCKER_HOST setting is left to redirect the
  CLI, and that the ~/.docker/config.json activation seeds the credential
  helpers without touching an existing file.

  On every configuration with `my.docker.enable`, the daemon configuration
  publishes ports on loopback for the default and for user-defined networks,
  and the weekly prune skips minikube's labelled objects. With the trait off,
  no docker unit exists and the user is not in the docker group.

  tests/docker-runtime.nix proves the same settings on a booted node.

  The builder collects every failure before it exits, so one red build names
  every affected configuration.
*/
{ pkgs, self }:
let
  inherit (pkgs) lib;

  configurations = import ./lib/configurations.nix { inherit pkgs self; };
  docker = configurations.withTrait "my.docker.enable" (config: config.my.docker.enable);

  esc = value: lib.escapeShellArg (toString value);

  fail = message: ''
    echo ${esc message} >&2
    failed=1
  '';

  systemUnits = config: "${config.system.build.etc}/etc/systemd/system";
  groupsOf = config: config.users.users.${config.my.user.name}.extraGroups;

  assertEnabled =
    { config, name, ... }:
    let
      units = systemUnits config;
      package = config.virtualisation.docker.package;
    in
    ''
      service=${esc "${units}/docker.service"}
      prune=${esc "${units}/docker-prune.service"}
      timer=${esc "${units}/docker-prune.timer"}
      if [ ! -e "$service" ] && [ ! -d "$service.d" ]; then
        ${fail "${name}: docker.service is missing or masked"}
      fi
      if [ ! -e ${esc "${units}/sockets.target.wants/docker.socket"} ]; then
        ${fail "${name}: sockets.target does not want docker.socket"}
      fi
      config=$(cat "$service" "$service.d"/*.conf 2>/dev/null | grep -o -m1 -- '--config-file=[^ ]*' | cut -d= -f2- || true)
      if ! jq -e '
        .ip == "127.0.0.1"
        and ."default-network-opts".bridge."com.docker.network.bridge.host_binding_ipv4" == "127.0.0.1"
      ' "''${config:-/dev/null}" > /dev/null; then
        ${fail "${name}: dockerd publishes ports beyond loopback, past the NixOS firewall"}
      fi
      if ! grep -qF -- '"system" "prune" "-f" "--filter=label!=created_by.minikube.sigs.k8s.io"' "$prune"; then
        ${fail "${name}: docker-prune.service does not skip minikube's labelled objects"}
      fi
      for line in OnCalendar=weekly Persistent=true RandomizedDelaySec=1h; do
        if ! grep -qx "$line" "$timer"; then
          ${fail "${name}: docker-prune.timer is missing, masked, or lacks a schedule line"}
        fi
      done
      export HOME=$TMPDIR
      for plugin in compose buildx; do
        if ! ${package}/bin/docker "$plugin" version > /dev/null; then
          ${fail "${name}: the Docker CLI lacks the Compose or Buildx plugin"}
        fi
      done
      ${lib.optionalString (!lib.elem "docker" (groupsOf config)) (
        fail "${name}: the user is not in the docker group"
      )}
    '';

  assertDisabled =
    { config, name, ... }:
    ''
      for unit in docker.service docker.service.d docker.socket docker-prune.timer; do
        if [ -e ${esc (systemUnits config)}/"$unit" ]; then
          ${fail "${name}: my.docker.enable is off but a docker unit exists"}
        fi
      done
      ${lib.optionalString (lib.elem "docker" (groupsOf config)) (
        fail "${name}: my.docker.enable is off but the user is in the docker group"
      )}
    '';

  assertUser =
    {
      config,
      name,
      user,
      ...
    }:
    let
      packages = config.environment.systemPackages;
      helper = lib.findFirst (p: (p.pname or "") == "docker-credential-sops") null packages;
      variables = (user.home.sessionVariables or { }) // (user.systemd.user.sessionVariables or { });
      seed = pkgs.writeText "docker-config-seed.sh" (user.home.activation.dockerConfig.data or "");
    in
    ''
      ${lib.optionalString (helper == null) (fail "${name}: docker-credential-sops is not installed")}
      ${lib.optionalString (config.virtualisation.podman.enable) (
        fail "${name}: Podman is still enabled"
      )}
      ${lib.optionalString (variables ? DOCKER_HOST || variables ? REGISTRY_AUTH_FILE) (
        fail "${name}: a session variable redirects the Docker CLI or its credentials"
      )}
      if ! python3 ${./lib/docker-config-effects.py} ${seed}; then
        ${fail "${name}: the ~/.docker/config.json seed contract failed"}
      fi
    '';
in
pkgs.runCommand "docker-engine-tests"
  {
    nativeBuildInputs = [
      pkgs.jq
      pkgs.python3
    ];
  }
  ''
    ${configurations.guard}
    ${docker.guard}
    failed=0

    ${lib.concatMapStringsSep "\n" assertUser configurations.entries}
    ${lib.concatMapStringsSep "\n" assertEnabled docker.enabled}
    ${lib.concatMapStringsSep "\n" assertDisabled docker.disabled}

    if [ "$failed" != 0 ]; then
      exit 1
    fi
    touch $out
  ''
