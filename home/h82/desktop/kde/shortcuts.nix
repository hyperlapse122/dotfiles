{ onePasswordGui, ... }:
{
  # 1Password skips the portal's BindShortcuts call when KDE already lists its
  # saved shortcut, and since xdg-desktop-portal-kde 6.7.4 the key then stays
  # unbound for the whole session. kglobalacceld binds this entry at login, and
  # runs only one action per key when 1Password does bind its own.
  # https://www.1password.community/developers-76/linux-kde-wayland-global-shortcut-ctrl-shift-space-does-not-work-after-1password-restarts-25707
  xdg.dataFile."applications/1password-quick-access.desktop".text = ''
    [Desktop Entry]
    Type=Application
    Name=1Password Quick Access
    Icon=1password
    Exec=${onePasswordGui}/bin/1password --quick-access
    NoDisplay=true
    X-KDE-Shortcuts=Ctrl+Shift+Space
  '';
}
