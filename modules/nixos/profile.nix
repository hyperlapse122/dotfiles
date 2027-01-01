{
  config,
  lib,
  pkgs,
  ...
}:
{
  # Every host imports this profile. Hardware-specific modules are imported
  # here too and stay inert until the host enables their trait, so every trait
  # option exists on every configuration.
  imports = [
    ./system/base.nix
    ./system/boot.nix
    ./system/boot-splash.nix
    ./desktop/desktop.nix
    ./desktop/unattended-login.nix
    ./desktop/user-avatar.nix
    ./desktop/winbox.nix
    ./desktop/fonts.nix
    ./system/nix-cleanup.nix
    ./system/nix-ld.nix
    ./system/agent-browser-deps.nix
    ./system/qt-cuda-app-deps.nix
    ./services/docker.nix
    ./services/minikube.nix
    ./services/ollama.nix
    ./services/printing.nix
    ./services/tailscale.nix
    ./services/resolved.nix
    ./services/ssh-server.nix
    ./system/secrets.nix
    ./system/desktop-ssh.nix
    ./wifi.nix
    ./wired-network.nix
    ./hardware/yubikey.nix
    ./hardware/nuphy-gem80.nix
    ./hardware/sennheiser-btd.nix
    ./hardware/dualsense.nix
    ./hardware/iphone-restore.nix
    ./hardware/bluetooth-audio.nix
    ./hardware/nvidia.nix
    ../shared/host.nix
  ];

  config.my = {
    docker.enable = lib.mkDefault true;
    # The first cluster start pulls images, so an installer console gets none.
    minikube.enable = lib.mkDefault (config.my.docker.enable && !config.my.bootstrap);
    printing.enable = lib.mkDefault true;
    cliAuth.enable = lib.mkDefault (!config.my.bootstrap);
    cliAuth.enableTokscaleToken = lib.mkDefault true;
    cliAuth.enableExaApiKey = lib.mkDefault true;
    cliAuth.enableContext7ApiKey = lib.mkDefault true;
    cliAuth.enableFigmaMcpClientSecret = lib.mkDefault true;
    cliAuth.enableSyntheticApiKey = lib.mkDefault true;
    cliAuth.enableOpenRouterApiKey = lib.mkDefault true;
    cliAuth.enableOpencodeGoApiKey = lib.mkDefault true;
    tailscale.enable = lib.mkDefault (!config.my.bootstrap);
    # A bootstrap install runs before the host's age identity exists, so its
    # Wi-Fi secrets could not decrypt and activation would log a sops error.
    wifi.sopsFile = lib.mkIf config.my.bootstrap (lib.mkDefault null);
  };

  config.sops.secrets.simlock-agent =
    lib.mkIf (!config.my.bootstrap && pkgs.stdenv.hostPlatform.isx86_64)
      {
        sopsFile = ../../secrets/hosts + "/${config.my.hostName}/simlock.yaml";
        key = "agent_token";
        owner = config.my.user.name;
        mode = "0400";
      };

  # Split DNS keeps MagicDNS names resolving on tailscale0 beside other links.
  # Enabling resolved also switches NetworkManager to its systemd-resolved
  # backend. Bootstrap configurations keep their resolvconf DNS.
  config.services.resolved.enable = lib.mkDefault (!config.my.bootstrap);

}
