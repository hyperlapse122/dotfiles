{
  config,
  lib,
  ...
}:
let
  cfg = config.my.docker;
in
{
  options.my.docker = {
    enable = lib.mkEnableOption "the rootful Docker Engine with the Compose and Buildx plugins";
  };

  config = lib.mkIf cfg.enable {
    # The nixpkgs docker package wraps the CLI with the Compose and Buildx
    # plugins.
    virtualisation.docker = {
      enable = true;
      # minikube does not recreate a node container that a prune removed, so a
      # stopped cluster would only come back through `minikube delete`; the
      # label filter keeps its container and network.
      autoPrune = {
        enable = true;
        dates = "weekly";
        randomizedDelaySec = "1h";
        flags = [ "--filter=label!=created_by.minikube.sigs.k8s.io" ];
      };
      # Docker's own iptables rules accept a published port before the NixOS
      # firewall sees it, so `-p 5432:5432` would be open to the LAN and the
      # tailnet. Publish on loopback unless the command names an address. `ip`
      # covers the default bridge, and the network option covers the networks
      # Compose and `docker network create` make.
      daemon.settings = {
        ip = "127.0.0.1";
        default-network-opts.bridge."com.docker.network.bridge.host_binding_ipv4" = "127.0.0.1";
      };
    };

    # Members of this group control the root daemon, which is equivalent to
    # passwordless root.
    users.users.${config.my.user.name}.extraGroups = [ "docker" ];

    # `--device /dev/kvm` gives a container a node with the host's mode, and
    # container users such as nixbld are not in the host's kvm group. Pin the
    # host mode so they get KVM rather than inherit systemd's dev-kvm-mode
    # build default. extraRules lands in 99-local.rules, so this MODE is
    # applied last, and static_node makes udevd apply it to the node
    # kmod-static-nodes creates before KVM loads. The tmpfiles entry covers
    # that node before udevd starts: tmpfiles applies the earliest-named
    # file's entry for a path, and the rules option lands in 00-nixos.conf,
    # ahead of systemd's static-nodes-permissions.conf. MODE precedes GROUP so
    # the line differs from systemd's own and tests/udev-device-access.nix can
    # tell them apart.
    services.udev.extraRules = ''
      KERNEL=="kvm", MODE="0666", GROUP="kvm", OPTIONS+="static_node=kvm"
    '';
    systemd.tmpfiles.rules = [ "z /dev/kvm 0666 - kvm -" ];
  };
}
