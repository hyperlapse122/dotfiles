{
  config,
  lib,
  pkgs,
  ...
}:
let
  credential = "/etc/credstore.encrypted/kwallet-password";
  keyName = "kwallet-password";
  pam = config.security.pam.services.sddm-autologin.rules.auth;
in
{
  config = lib.mkIf config.my.unattendedLogin.enable {
    services.displayManager.autoLogin = {
      enable = true;
      user = config.my.user.name;
    };

    # An autologin has no password for pam_kwallet, which would leave the wallet
    # shut and the card PIN and SSH key password in it out of reach. This unit
    # puts the password in root's kernel keyring, where pam_systemd_loadkey
    # picks it up. Without the sealed file, or when the TPM refuses it, the
    # login still happens and only the wallet stays locked.
    systemd.services.kwallet-password = {
      description = "Load the sealed KWallet password for the unattended login";
      wantedBy = [ "display-manager.service" ];
      before = [ "display-manager.service" ];
      unitConfig.ConditionPathExists = credential;
      serviceConfig = {
        Type = "oneshot";
        LoadCredentialEncrypted = "${keyName}:${credential}";
        # Setting the timeout needs root's keyring linked into the session.
        KeyringMode = "shared";
      };
      script = ''
        key=$(${pkgs.keyutils}/bin/keyctl padd user ${keyName} @u < "$CREDENTIALS_DIRECTORY/${keyName}")
        ${pkgs.keyutils}/bin/keyctl timeout "$key" 120
      '';
    };

    systemd.services.display-manager.serviceConfig.KeyringMode = "inherit";

    security.pam.services.sddm-autologin.rules.auth = {
      kwallet-password = {
        order = pam.permit.order - 20;
        # Skip pam_kwallet when there is no key: it would ask for a password
        # nobody is there to type.
        control = "[success=ignore default=1]";
        modulePath = "${config.systemd.package}/lib/security/pam_systemd_loadkey.so";
        settings.keyname = keyName;
      };
      kwallet = {
        order = pam.permit.order - 10;
        control = "optional";
        modulePath = "${pkgs.kdePackages.kwallet-pam}/lib/security/pam_kwallet5.so";
      };
    };
  };
}
