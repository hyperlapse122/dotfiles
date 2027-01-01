/*
  VM check interface:

    import ./tests/unattended-login.nix { inherit pkgs; }

  Boots the real desktop and unattended-login modules with an emulated TPM, on
  two machines that run side by side.

  Verifies:
  - Every boot logs the user into an active local Plasma session with the
    screen locked, and input alone does not unlock it. The lock is read from
    KScreenLocker, because a lock at session start precedes its logind
    connection and never sets LockedHint.
  - With no sealed password, or one the TPM cannot open, the login still
    works and the wallet stays shut.
  - After the password is sealed the way docs/install.md says, each reboot
    opens the wallet with nobody typing, and a secret stored before a reboot
    reads back after it.
*/
{ pkgs }:
let
  password = "synthetic-wallet-password";
  node =
    { lib, pkgs, ... }:
    {
      imports = [
        ../modules/shared/host.nix
        ../modules/nixos/desktop/desktop.nix
        ../modules/nixos/desktop/unattended-login.nix
      ];
      my.user.name = "owner";
      my.user.home = "/home/owner";
      my.unattendedLogin.enable = true;
      # Unfree, and no part of the login.
      programs._1password.enable = lib.mkForce false;
      programs._1password-gui.enable = lib.mkForce false;
      users.users.owner = {
        isNormalUser = true;
        uid = 1000;
        inherit password;
      };
      environment.systemPackages = [ pkgs.libsecret ];
      virtualisation = {
        memorySize = 4096;
        cores = 4;
        tpm.enable = true;
      };
    };
in
pkgs.testers.nixosTest {
  name = "unattended-login";
  nodes.sealed = node;
  nodes.unsealed = node;
  testScript = ''
    SEALED = "/etc/credstore.encrypted/kwallet-password"

    def user(command):
        return (
            "runuser -u owner -- env XDG_RUNTIME_DIR=/run/user/1000 "
            "DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus " + command
        )

    locked = user("busctl --user call org.freedesktop.ScreenSaver /ScreenSaver org.freedesktop.ScreenSaver GetActive") + " | grep -qx 'b true'"
    wallet_open = user("busctl --user get-property org.freedesktop.secrets /org/freedesktop/secrets/collection/kdewallet org.freedesktop.Secret.Collection Locked") + " | grep -qx 'b false'"

    def check_locked_desktop(machine):
        machine.wait_until_succeeds(user("systemctl --user is-active graphical-session.target"), timeout=120)
        machine.wait_until_succeeds(locked, timeout=30)
        machine.succeed(
            "session=$(loginctl show-seat seat0 -p ActiveSession --value); "
            "test \"$(loginctl show-session $session -p Name -p Service -p Active --value | sort | xargs)\" = 'owner sddm-autologin yes'"
        )
        machine.send_key("ret")
        machine.send_monitor_command("mouse_move 40 40")
        machine.succeed(locked)

    # A power cut, which is also quicker than stopping the Plasma session.
    def reboot(machine):
        machine.succeed("sync")
        machine.crash()
        machine.start()

    start_all()

    with subtest("no sealed password"):
        check_locked_desktop(unsealed)
        unsealed.fail(wallet_open)
        unsealed.succeed("install -d -m 700 /etc/credstore.encrypted", "echo broken > " + SEALED)
        reboot(unsealed)

    with subtest("sealed password opens the wallet"):
        check_locked_desktop(sealed)
        sealed.succeed(
            "install -d -m 700 /etc/credstore.encrypted",
            "printf %s ${password} | systemd-creds encrypt --name=kwallet-password "
            "--with-key=tpm2 --tpm2-pcrs=7 - " + SEALED,
        )
        reboot(sealed)
        check_locked_desktop(sealed)
        sealed.wait_until_succeeds(wallet_open, timeout=30)
        # KWallet writes its file a few seconds after the change.
        checksum = "sha256sum /home/owner/.local/share/kwalletd/kdewallet.kwl"
        before = sealed.succeed(checksum).strip()
        sealed.succeed("printf %s stored | timeout 20 " + user("secret-tool store --label=probe probe one"))
        sealed.wait_until_succeeds("test \"$(" + checksum + ")\" != '" + before + "'", timeout=30)

    with subtest("the same wallet opens after another reboot"):
        reboot(sealed)
        check_locked_desktop(sealed)
        sealed.wait_until_succeeds(wallet_open, timeout=30)
        assert sealed.succeed("timeout 20 " + user("secret-tool lookup probe one")) == "stored"

    with subtest("unusable sealed password"):
        check_locked_desktop(unsealed)
        unsealed.succeed("systemctl is-failed kwallet-password.service")
        unsealed.fail(wallet_open)
  '';
}
