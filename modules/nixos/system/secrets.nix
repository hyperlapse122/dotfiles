{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.my.cliAuth;
  accounts = import ../../shared/cli-accounts.nix;
  credentials = lib.importJSON ../../shared/cli-credentials.json;
  enabledCredentials = lib.filterAttrs (
    _: spec: !(spec ? nixosOption) || cfg.${spec.nixosOption}
  ) credentials;
  groups = lib.unique (lib.mapAttrsToList (_: spec: spec.group) credentials);
  missingGroups = lib.filter (group: (cfg.sopsFiles.${group} or null) == null) (
    lib.unique (lib.mapAttrsToList (_: spec: spec.group) enabledCredentials)
  );
  available = missingGroups == [ ];
  missingPaths = lib.concatMapStringsSep ", " (group: "secrets/${group}.yaml") missingGroups;
  publisher = import ../../../packages/publish-cli-auth.nix { inherit pkgs; };
  opencode = import ../../../packages/opencode.nix { inherit pkgs; };
  agentTools = import ../../../packages/agent-tools.nix { inherit pkgs; };
  opencodeCredentials = lib.optional cfg.enableOpencodeGoApiKey "opencode-go=/run/secrets/cli-auth/opencode_go_api_key";
  # Runs a credential importer as the user, handing it each published key file.
  userCredentialSync =
    helper: flag: binary: specs:
    lib.escapeShellArgs (
      [
        "${pkgs.util-linux}/bin/runuser"
        "-u"
        config.my.user.name
        "--"
        "${pkgs.coreutils}/bin/env"
        "HOME=${config.my.user.home}"
        helper
        flag
        binary
      ]
      ++ lib.concatMap (spec: [
        "--credential"
        spec
      ]) specs
    );
  opencodeCommand =
    userCredentialSync "${agentTools.opencodeAuthSync}/bin/opencode-auth-sync" "--opencode"
      "${opencode}/bin/opencode"
      opencodeCredentials;
  publishCommand = lib.escapeShellArgs [
    "${pkgs.util-linux}/bin/runuser"
    "-u"
    config.my.user.name
    "--"
    "${publisher}/bin/publish-cli-auth"
    "--source"
    "/run/secrets/cli-auth"
    "--home"
    config.my.user.home
    "--github-user"
    cfg.githubUser
    "--gitlab-user"
    cfg.gitlabUser
    "--jpi-user"
    cfg.jpiUser
  ];
  dockerCredentialHelper = import ../../../packages/docker-credential-sops.nix {
    inherit pkgs;
    routingTable = import ../../shared/cli-registries.nix {
      dir = "/run/secrets/cli-auth";
      users = {
        github = cfg.githubUser;
        gitlab = cfg.gitlabUser;
        jpi = cfg.jpiUser;
        docker = cfg.dockerUser;
      };
    };
  };
in
{
  options.my.cliAuth = {
    enable = lib.mkEnableOption "CLI authentication publication during activation";
    sopsFiles = lib.mkOption {
      type = lib.types.attrsOf (lib.types.nullOr lib.types.path);
      default = { };
      description = "Encrypted YAML files indexed by CLI credential group. Missing inputs fail at activation.";
    };
    ageKeyFile = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/sops-nix/key.txt";
      description = "Runtime age identity restored once with the YubiKey.";
    };
    githubUser = lib.mkOption {
      type = lib.types.str;
      default = accounts.github;
    };
    gitlabUser = lib.mkOption {
      type = lib.types.str;
      default = accounts.gitlab;
    };
    jpiUser = lib.mkOption {
      type = lib.types.str;
      default = accounts.jpi;
    };
    dockerUser = lib.mkOption {
      type = lib.types.str;
      default = accounts.docker;
    };
    enableDockerToken = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Decrypt docker_token from the NixOS-only Docker registry ciphertext.";
    };
    enableTokscaleToken = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Decrypt tokscale_token for the tokscale wrapper, which reads it at run time.";
    };
    enableExaApiKey = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Decrypt exa_api_key for the Exa MCP server wrapper, which reads it at run time.";
    };
    enableContext7ApiKey = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Decrypt context7_api_key for the Context7 MCP server wrapper, which reads it at run time and runs anonymously without it.";
    };
    enableFigmaMcpClientSecret = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Decrypt figma_mcp_client_secret for pi's Figma MCP client, which reads it at run time.";
    };
    enableSyntheticApiKey = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Decrypt synthetic_api_key for pi, whose auth.json runs a command that reads it at run time.";
    };
    enableOpenRouterApiKey = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Decrypt openrouter_api_key for decide, which reads it.";
    };
    enableOpencodeGoApiKey = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Decrypt opencode_go_api_key for the OpenCode Go provider, which the OpenCode activation imports into its credential store.";
    };
  };
  config = lib.mkMerge [
    {
      environment.systemPackages = [ dockerCredentialHelper ];
      my.cliAuth.sopsFiles = lib.genAttrs groups (
        group:
        let
          file = ../../../secrets + "/${group}.yaml";
        in
        lib.mkDefault (if builtins.pathExists file then file else null)
      );
    }
    (lib.mkIf cfg.enable (
      lib.mkMerge [
        {
          systemd.services.sops-install-secrets = {
            wantedBy = [ "sysinit.target" ];
            requiredBy = [ "sysinit-reactivation.target" ];
            after = [
              "local-fs.target"
              "systemd-sysusers.service"
              "userborn.service"
            ];
            before = [
              "sysinit.target"
              "sysinit-reactivation.target"
            ];
            unitConfig = {
              DefaultDependencies = "no";
              RequiresMountsFor = [
                config.my.user.home
                cfg.ageKeyFile
              ];
            };
            serviceConfig = {
              Type = "oneshot";
              # A successful oneshot must be inactive so unchanged switches re-run it.
              RemainAfterExit = lib.mkForce false;
            };
          };
        }
        (lib.mkIf available {
          sops = {
            age = {
              keyFile = cfg.ageKeyFile;
              generateKey = false;
              sshKeyPaths = [ ];
            };
            gnupg.sshKeyPaths = [ ];
            useSystemdActivation = true;
            secrets = lib.mapAttrs' (
              field: spec:
              lib.nameValuePair "cli-auth/${field}" {
                key = field;
                sopsFile = cfg.sopsFiles.${spec.group};
                owner = config.my.user.name;
                mode = "0400";
              }
            ) enabledCredentials;
          };
          systemd.services.sops-install-secrets.serviceConfig.ExecStartPost = [
            publishCommand
          ]
          ++ lib.optional (opencodeCredentials != [ ]) opencodeCommand;
        })
        (lib.mkIf (!available) {
          systemd.services.sops-install-secrets.serviceConfig.ExecStart =
            pkgs.writeShellScript "missing-cli-secrets" ''
              echo 'CLI authentication not provisioned: prepare ${missingPaths} and restore the local age identity. See secrets/README.md.' >&2
              exit 1
            '';
        })
      ]
    ))
  ];
}
