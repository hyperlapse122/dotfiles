{ lib, ... }:
{
  # Host facts and traits, declared once and imported by every assembly: the
  # NixOS and Darwin systems and their Home Manager users. Modules and checks
  # branch on these values, never on a host name.
  options.my = {
    bootstrap = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Install without private boot keys or user authentication secrets.";
    };

    hostName = lib.mkOption {
      type = lib.types.str;
      description = "The host's name, taken from its directory under hosts/.";
    };

    kind = lib.mkOption {
      type = lib.types.enum [
        "nixos"
        "darwin"
      ];
      default = "nixos";
      description = "Whether the host runs NixOS or macOS.";
    };

    sccache = {
      enable = lib.mkEnableOption "local compiler caching with sccache";
      cacheDir = lib.mkOption {
        type = lib.types.strMatching "[^/].*";
        default = ".cache/sccache";
        description = "Local sccache directory relative to the user's home directory.";
      };
      cacheSizeGiB = lib.mkOption {
        type = lib.types.ints.positive;
        default = 10;
        description = "Maximum size of the local sccache cache in GiB.";
      };
    };

    desktopSSH.publicKey = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = "Public SSH metadata shared by the desktop provisioner and user agent.";
    };

    locale = {
      name = lib.mkOption {
        type = lib.types.str;
        default = "C.UTF-8";
        description = "OS Locale used when no user formatting preference is present.";
      };
      language = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "Persistent OS message-language fallback, derived by the host assembly.";
      };
    };

    user = {
      name = lib.mkOption {
        type = lib.types.str;
        description = "The account the user environment is applied to.";
      };
      home = lib.mkOption {
        type = lib.types.str;
        description = "The home directory of that account.";
      };
      gpgKey = lib.mkOption {
        type = lib.types.strMatching "[0-9A-F]{40}";
        default = "621512777E6933FEB4458FDC4945855D4F283F05";
        description = "Fingerprint of the user's OpenPGP card key, which Git signs with and the shared agent instructions name as the user's SOPS recipient.";
      };
    };

    # The T3 Code settings that depend on what the host has. The rest of the
    # application's settings are the same on every host and live in
    # home/h82/t3code/settings.nix. These reach the Home Manager user through
    # lib/host-facts.nix, which projects every option this module declares.
    t3code = {
      speech = {
        modelId = lib.mkOption {
          type = lib.types.str;
          default = "handy-computer/parakeet-unified-en-0.6b-gguf";
          description = "The speech-to-text model T3 Code loads on this host, named by the catalog id it downloads.";
        };
        acceleration = lib.mkOption {
          type = lib.types.strMatching "(auto|cpu|gpu:.+)";
          default = "auto";
          description = "What T3 Code runs the speech models on: automatic detection, the CPU, or the GPU named after `gpu:`.";
        };
        models = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          example = [ "handy-computer/Qwen3-ASR-0.6B-gguf" ];
          description = "Further speech models this host keeps downloaded, named by catalog id from packages/t3code-speech.nix, so switching to one in T3 Code needs no download. The selected model and the voice-activity and alignment models are always installed.";
        };
      };
      readAloud.model = lib.mkOption {
        type = lib.types.str;
        default = "qwen3-tts-1.7b";
        example = "kokoro-82m";
        description = "The text-to-speech model this host reads aloud with, named by catalog id from packages/t3code-speech.nix.";
      };
      voice.microphone = lib.mkOption {
        type = lib.types.str;
        default = "";
        description = "The microphone T3 Code records from, as its device id; empty means the system default, which is the only value that survives a host whose device ids differ.";
      };
      desktop = {
        exposure = lib.mkOption {
          type = lib.types.enum [
            "local-only"
            "network-accessible"
          ];
          default = "local-only";
          description = "Whether this host's T3 Code server listens only on this machine or on every interface.";
        };
        tailscaleServe = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "Whether T3 Code publishes this host's server over Tailscale Serve.";
        };
      };
    };

    cuda.enable = lib.mkEnableOption "CUDA inference on NVIDIA-equipped hosts";
    nuphyGem80.enable = lib.mkEnableOption "device access for the NuPhy Gem80 configurator and firmware flashing";
    sshServer.enable = lib.mkEnableOption "an OpenSSH server that accepts only the user, authenticated by the OpenPGP card's authentication subkey (NixOS hosts only)";
    unattendedLogin.enable = lib.mkEnableOption "logging the user into Plasma at boot with the screen locked, and unlocking KWallet with the password sealed to the TPM in /etc/credstore.encrypted/kwallet-password (NixOS hosts only)";
    tlsInspectionCa.enable = lib.mkEnableOption "trust for the TLS inspection CA in secrets/hosts/<host>/tls-inspection-ca.yaml, through a combined CA bundle and macOS admin trust (macOS hosts only)";
    networkRecovery.enable = lib.mkEnableOption "a root daemon that repairs the network after a network switch leaves the Mac offline, and a shorter Claude Code stream idle timeout (macOS hosts only)";
    wiredNetwork.enable = lib.mkEnableOption "the static IPv4, DNS, and IPv6-off settings in secrets/hosts/<host>/wired-network.yaml for the wired adapter with the declared MAC, rendered into a NetworkManager profile on production outputs (NixOS hosts only)";
  };
}
