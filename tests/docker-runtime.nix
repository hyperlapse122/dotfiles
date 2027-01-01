/*
  Check interface:

    import ./tests/docker-runtime.nix { inherit pkgs; }

  Boots a node with the NixOS Docker module and a second node on the same
  network. As h82, through the group alone, it proves:
  - a port published without an address answers on loopback and not from the
    other node, on the default bridge, a user-defined network, and a Compose
    project, while an explicit 0.0.0.0 stays reachable, so the refusals come
    from the binding;
  - the Compose and Buildx plugins work against the daemon;
  - docker-prune.service removes an unlabelled stopped container, unused
    network, and dangling image, and keeps a tagged image, a named volume, and
    a stopped container and network labelled the way minikube labels its node.
*/
{ pkgs }:
let
  root = pkgs.buildEnv {
    name = "docker-runtime-image-root";
    paths = [ pkgs.busybox ];
    pathsToLink = [ "/bin" ];
  };

  # Distinct Cmd values give the images distinct IDs, so untagging one leaves
  # it dangling instead of removing a second tag from a shared image.
  image =
    name: cmd:
    pkgs.dockerTools.buildImage {
      inherit name;
      tag = "latest";
      copyToRoot = root;
      config.Cmd = cmd;
    };
  web = image "web" [
    "/bin/httpd"
    "-f"
    "-h"
    "/bin"
  ];
  dangling = image "dangling" [ "/bin/sh" ];

  project = pkgs.writeTextDir "compose.yaml" ''
    services:
      web:
        image: web:latest
        pull_policy: never
        ports: ["8083:80"]
  '';
  build = pkgs.writeTextDir "Dockerfile" ''
    FROM web:latest
    RUN ["/bin/busybox", "touch", "/built"]
  '';
in
pkgs.testers.nixosTest {
  name = "docker-runtime";
  nodes.peer = { };
  nodes.machine = {
    imports = [
      ../modules/nixos/services/docker.nix
      ../modules/shared/host.nix
    ];
    my.user.name = "h82";
    my.docker.enable = true;
    users.users.h82 = {
      isNormalUser = true;
      uid = 1000;
    };
    virtualisation.memorySize = 2048;
    virtualisation.diskSize = 4096;
  };
  testScript = ''
    def user(command):
        return machine.succeed(f"su - h82 -c {command!r}")

    start_all()
    machine.wait_for_unit("docker.service")
    peer.wait_for_unit("multi-user.target")
    # Stop the timer so a scheduled run cannot prune the seeded objects early.
    machine.succeed("systemctl stop docker-prune.timer")

    user("docker load -i ${web}")
    user("docker load -i ${dangling}")

    user("docker network create custom")
    user("docker run -d --name default-net -p 8081:80 web")
    user("docker run -d --name custom-net --network custom -p 8082:80 web")
    user("docker compose -p probe -f ${project}/compose.yaml up -d")
    user("docker run -d --name open -p 0.0.0.0:8084:80 web")
    for port in (8081, 8082, 8083, 8084):
        machine.wait_until_succeeds(f"curl -fsS -o /dev/null http://127.0.0.1:{port}/busybox", timeout=60)
    peer.succeed("curl -fsS -m 5 -o /dev/null http://machine:8084/busybox")
    for port in (8081, 8082, 8083):
        peer.fail(f"curl -fsS -m 5 -o /dev/null http://machine:{port}/busybox")

    user("docker buildx build --network none -t built ${build}")
    user("docker run --rm built /bin/busybox test -e /built")

    # Untagging an image a container uses leaves the image dangling.
    user("docker create --name holder dangling")
    user("docker rmi -f dangling")
    user("docker rm holder")
    assert len(user("docker images --filter dangling=true --quiet").split()) == 1
    user("docker stop -t 1 default-net")
    user("docker volume create keep-vol")
    user("docker network create unused-net")
    label = "created_by.minikube.sigs.k8s.io=true"
    user(f"docker network create --label {label} minikube")
    user(f"docker create --name minikube --label {label} web")

    def names(kind, flags=""):
        return user(f"docker {kind} ls {flags} --format '{{{{.Name}}}}'").split()

    machine.succeed("systemctl start docker-prune.service")
    containers = user("docker ps -a --format '{{.Names}}'").split()
    assert "default-net" not in containers and "minikube" in containers, containers
    assert "custom-net" in containers, containers
    networks = names("network")
    assert "unused-net" not in networks and "minikube" in networks, networks
    assert "keep-vol" in names("volume")
    assert user("docker images --filter dangling=true --quiet").split() == []
    assert "web:latest" in user("docker images --format '{{.Repository}}:{{.Tag}}'").split()
  '';
}
