{ config, ... }:
{
  imports = [
    ./hardware.nix
    ./disko.nix
  ];
  my.user.name = "h82";
  my.user.home = "/home/h82";
  home-manager.users.${config.my.user.name}.home.sessionVariables = {
    SCCACHE_DIR = "${config.my.user.home}/.cache/sccache";
    SCCACHE_CACHE_SIZE = "10G";
  };
  my.nuphyGem80.enable = true;
  # T3 Code's multilingual recognizer, because the English-only default cannot
  # transcribe Korean. The app picks the accelerator itself.
  my.t3code.speech.modelId = "handy-computer/Qwen3-ASR-1.7B-gguf";
  my.printing.queues = [ "office" ];
  my.tailscale.advertiseRoutes = !config.my.bootstrap;
  my.wiredNetwork.enable = true;
  # Used remotely, so a reboot must bring the whole session back by itself.
  my.unattendedLogin.enable = !config.my.bootstrap;
  # The UUID matches the profile first made by hand in
  # /etc/NetworkManager/system-connections, so this replaces it rather than
  # adding a second profile with the same id.
  networking.networkmanager.ensureProfiles.profiles = {
    internal = {
      connection = {
        id = "internal";
        uuid = "c3663f3b-ead0-46fa-9a1e-9d312c2b7bcb";
        type = "ethernet";
        interface-name = "enp3s0";
      };
      ipv4.method = "auto";
      ipv6.method = "auto";
    };
  };
  fileSystems."/mnt/data" = {
    device = "/dev/disk/by-id/ata-ST2000DM008-2UB102_ZK30PHAD-part1";
    fsType = "exfat";
    options = [
      "nofail"
      "uid=1000"
      "gid=100"
      "dmask=0022"
      "fmask=0133"
    ];
  };
}
