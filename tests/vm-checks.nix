/*
  VM check set interface:

    import ./tests/vm-checks.nix { inherit pkgs inputs; }

  The VM tests, each needing /dev/kvm and the `nixos-test` and `kvm`
  system features. flake.nix exposes them as
  `legacyPackages.x86_64-linux.vmChecks`, outside `checks`, so `nix flake
  check` stays fast and runs without KVM. Build one with
  `nix build .#vmChecks.<name>`, or every one with `nix build .#vmChecks.all`.
  These VM checks run locally when needed.

  A new VM test belongs here, not in `checks`; the `vm-checks-guard` check
  fails when one is registered there.
*/
{
  pkgs,
  inputs,
}:
{
  boot-layout = import ./boot-layout.nix { inherit pkgs inputs; };
  auth-provisioning = import ./auth-provisioning.nix { inherit pkgs inputs; };
  desktop-ssh-integration = import ./desktop-ssh-integration.nix { inherit pkgs; };
  desktop-ssh-session = import ./desktop-ssh-session.nix { inherit pkgs inputs; };
  wifi-provisioning = import ./wifi-provisioning.nix { inherit pkgs inputs; };
  tailscale-provisioning = import ./tailscale-provisioning.nix { inherit pkgs inputs; };
  docker-registry-auth = import ./docker-registry-auth.nix { inherit pkgs inputs; };
  docker-runtime = import ./docker-runtime.nix { inherit pkgs; };
  nvidia-cdi = import ./nvidia-cdi.nix { inherit pkgs; };
  unattended-login = import ./unattended-login.nix { inherit pkgs; };
  ollama-boot = import ./ollama-boot.nix { inherit pkgs; };
}
