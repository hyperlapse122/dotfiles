{
  config,
  lib,
  ...
}:
let
  cfg = config.my.wiredNetwork;
  inherit (config.my) hostName;
  keys = [
    "mac"
    "ipv4_address"
    "ipv4_router"
    "dns"
  ];
  secret = key: "wired-network/${key}";
  variable = key: "WIRED_" + lib.toUpper key;
  placeholder = key: "$" + variable key;
in
{
  options.my.wiredNetwork.file = lib.mkOption {
    type = lib.types.nullOr lib.types.path;
    default = import ../../lib/host-secret-file.nix hostName "wired-network.yaml";
    description = "Encrypted YAML declaring the wired adapter's `mac`, `ipv4_address` (address/prefix), `ipv4_router`, and `dns` (servers, each followed by `;`), decrypted with the host identity.";
  };

  config = lib.mkIf (cfg.enable && !config.my.bootstrap) {
    assertions = [
      {
        assertion = cfg.file != null;
        message = "${hostName}: my.wiredNetwork.enable needs secrets/hosts/${hostName}/wired-network.yaml; see secrets/README.md.";
      }
    ];

    sops.age.keyFile = config.my.cliAuth.ageKeyFile;
    sops.age.generateKey = false;

    sops.secrets = lib.listToAttrs (
      map (key: {
        name = secret key;
        value = {
          sopsFile = cfg.file;
          inherit key;
          owner = "root";
          mode = "0400";
        };
      }) keys
    );

    sops.templates."wired-network.env".content = lib.concatMapStrings (key: ''
      ${variable key}=${config.sops.placeholder.${secret key}}
    '') keys;

    systemd.services."NetworkManager-ensure-profiles" = {
      after = [ "sops-install-secrets.service" ];
      wants = [ "sops-install-secrets.service" ];
    };

    networking.networkmanager.ensureProfiles = {
      environmentFiles = [ config.sops.templates."wired-network.env".path ];
      profiles.wired-static = {
        connection = {
          id = "wired-static";
          type = "ethernet";
          autoconnect-priority = 10;
        };
        ethernet.mac-address = placeholder "mac";
        ipv4 = {
          method = "manual";
          address1 = "${placeholder "ipv4_address"},${placeholder "ipv4_router"}";
          dns = placeholder "dns";
        };
        ipv6.method = "disabled";
      };
    };
  };
}
