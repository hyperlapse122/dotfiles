{
  my.user.name = "hyperlapse";
  my.user.home = "/Users/hyperlapse";
  my.sccache = {
    enable = true;
    cacheDir = "Library/Caches/Mozilla.sccache";
    cacheSizeGiB = 10;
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
