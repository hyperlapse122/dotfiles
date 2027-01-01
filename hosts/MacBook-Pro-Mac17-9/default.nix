{ config, ... }:
{
  my.user.name = "hyperlapse";
  my.user.home = "/Users/hyperlapse";
  home-manager.users.${config.my.user.name}.home.sessionVariables = {
    SCCACHE_DIR = "${config.my.user.home}/Library/Caches/Mozilla.sccache";
    SCCACHE_CACHE_SIZE = "10G";
  };
  my.tlsInspectionCa.enable = true;
  my.networkRecovery.enable = true;
  # The multilingual Qwen3 recognizer, which the app runs on this machine's
  # Apple-silicon GPU once its own detection picks it, and the access posture
  # the other machines connect back through.
  my.t3code = {
    speech.modelId = "handy-computer/Qwen3-ASR-1.7B-gguf";
    desktop.exposure = "network-accessible";
    desktop.tailscaleServe = true;
  };
  # Work apps that Company Portal installs on this Mac only.
  my.dock.hostApps = [
    "/Applications/Microsoft Outlook.app"
    "/Applications/Microsoft Teams.app"
    "/Applications/Microsoft Word.app"
    "/Applications/Microsoft Excel.app"
    "/Applications/Microsoft PowerPoint.app"
  ];
}
