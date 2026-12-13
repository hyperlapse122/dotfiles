{ config, lib, ... }:
let
  inherit (config.my.user) home;
in
{
  options.my.dock.hostApps = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [ ];
    example = [ "/Applications/Microsoft Outlook.app" ];
    description = "App bundle paths this host pins to the Dock between personal apps and Ghostty, for apps only this host installs.";
  };

  # The declared Dock replaces the pinned apps and right-side items on every
  # apply. Keys left null here, such as position, auto-hide, magnification,
  # and the minimize settings, are never written and stay the user's.
  config.system.defaults.dock = {
    persistent-apps = [
      "/System/Applications/Apps.app"
      "/Applications/Google Chrome.app"
      "/System/Applications/App Store.app"
      "/System/Applications/Mail.app"
      "/System/Applications/Calendar.app"
      "/System/Applications/Reminders.app"
      "/System/Applications/Notes.app"
      "/System/Applications/Messages.app"
      "/Applications/KakaoTalk.app"
      "/Applications/Telegram Desktop.app"
      "/Applications/Discord.app"
      "/System/Applications/FaceTime.app"
      "/System/Applications/Phone.app"
      "/System/Applications/Photos.app"
      "/System/Applications/Music.app"
      "/System/Applications/iPhone Mirroring.app"
    ]
    ++ config.my.dock.hostApps
    ++ [ "/Applications/Ghostty.app" ]
    ++ [
      "${home}/Applications/Home Manager Apps/Orca.app"
      "${home}/Applications/Home Manager Apps/${import ../../packages/t3code-app-bundle.nix}"
      "/Applications/Claude.app"
      "/Applications/Claude Duet.app"
    ];
    persistent-others = [
      {
        folder = {
          path = "${home}/Downloads";
          arrangement = "date-added";
          displayas = "stack";
          showas = "fan";
        };
      }
    ];
    show-recents = false;
    tilesize = 32;
  };
}
