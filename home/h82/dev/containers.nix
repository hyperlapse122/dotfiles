{
  config,
  lib,
  pkgs,
  ...
}:
let
  # The Docker CLI looks Docker Hub up by its index URL; other tools that read
  # this file, such as skopeo, use docker.io.
  credHelpers = lib.genAttrs [
    "docker.io"
    "https://index.docker.io/v1/"
    "ghcr.io"
    "registry.gitlab.com"
    "registry.jpi.app"
  ] (_: "sops");
  initialConfig = builtins.toJSON { inherit credHelpers; };
  home = config.home.homeDirectory;
in
lib.mkMerge [
  # The system's rootful Docker Engine (modules/nixos/services/docker.nix)
  # listens on the CLI's default socket. `docker login` and `docker context`
  # write config.json, so it is seeded once rather than linked.
  (lib.mkIf (config.my.kind != "darwin") {
    home.activation.dockerConfig = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
          DOCKER_DIR="$HOME/.docker"
          DOCKER_FILE="$DOCKER_DIR/config.json"
          if [ ! -e "$DOCKER_FILE" ] && [ ! -L "$DOCKER_FILE" ]; then
            run mkdir -p "$DOCKER_DIR"
            run chmod 0700 "$DOCKER_DIR"
            if [[ -v DRY_RUN ]]; then
              echo "Creating $DOCKER_FILE with initial credHelpers"
            else
              cat <<'EOF' > "$DOCKER_FILE"
      ${initialConfig}
      EOF
              chmod 0600 "$DOCKER_FILE"
            fi
          fi
    '';
  })

  # On macOS Colima runs the Docker Engine in a Linux VM. The CLI package
  # carries the Compose and Buildx plugins.
  (lib.mkIf (config.my.kind == "darwin") {
    home.packages = [
      pkgs.docker-client
      (pkgs.writeScriptBin "macos-bwrap" (builtins.readFile ../../../scripts/macos-bwrap))
    ];

    # The socket bind-mounted into a container is a path inside the VM, where
    # the Engine listens on the standard path.
    home.sessionVariables.TESTCONTAINERS_DOCKER_SOCKET_OVERRIDE = "/var/run/docker.sock";

    services.colima = {
      enable = true;
      package = import ../../../packages/colima.nix { inherit pkgs; };
      dockerPackage = pkgs.docker-client;
      profiles.default = {
        isService = true;
        # Selects the `colima` Docker context in ~/.docker/config.json, which
        # also covers apps that start without the login shell's DOCKER_HOST.
        isActive = true;
        setDockerHost = true;
        settings = {
          runtime = "docker";
          vmType = "vz";
          mountType = "virtiofs";
          cpu = 6;
          memory = 12;
          disk = 100;
          binfmt = true;
          autoActivate = true;
          # Home Manager owns ~/.ssh/config; Colima would replace its link with
          # a file to add an Include line.
          sshConfig = false;
          # Ubuntu's AppArmor strips the capabilities of an unprivileged user
          # namespace, which breaks bwrap (scripts/macos-bwrap) and other
          # sandboxes even in an unconfined container.
          provision = [
            {
              mode = "system";
              script = "sysctl -w kernel.apparmor_restrict_unprivileged_userns=0";
            }
          ];
          # A bind mount from a path the VM does not share is silently an empty
          # directory. Naming any mount drops Colima's default, the home
          # directory. $TMPDIR is /var/folders, whose physical path starts with
          # /private. The VM keeps its own /tmp.
          mounts =
            map
              (location: {
                inherit location;
                writable = true;
              })
              [
                home
                "/private/tmp"
                "/var/folders"
                "/private/var/folders"
              ];
        };
      };
    };
  })
]
