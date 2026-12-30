{
  description = "Declarative NixOS configuration for personal hosts";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    lanzaboote = {
      url = "github:nix-community/lanzaboote/v1.2.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Applies the system layer of a macOS host, with Home Manager inside it.
    nix-darwin = {
      url = "github:nix-darwin/nix-darwin/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Installs Homebrew itself on a macOS host, so the first apply needs no
    # manual Homebrew install; nix-darwin's homebrew module installs the casks.
    nix-homebrew = {
      url = "github:zhaofengli/nix-homebrew";
      inputs.brew-src.url = "github:Homebrew/brew/main";
    };
    # The pi coding agent. The URL tracks the default branch, so flake.lock
    # alone pins the revision and `nix flake update` moves it. The package
    # comes from this input's packages output, and home/h82/agents/pi.nix
    # declares the pstack plugin for it.
    pi = {
      url = "github:earendil-works/pi";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Pinned to a release tag rather than a branch, and the registry in
    # home/h82/agents/agent-plugin-pins.nix records the revision that tag is expected to
    # name. A tag is mutable and a relock re-resolves the ref, so the tag alone
    # is not a pin -- the agent-plugins check compares this input's locked
    # revision against that recorded value and fails when upstream moves it.
    pstack-plugin = {
      url = "github:michael-denyer/pstack-claude/v1.0.4";
      flake = false;
    };
    korean-skills = {
      url = "github:DaleSeo/korean-skills/v1.0.0";
      flake = false;
    };
    # Published skills, installed unchanged. Each is pinned to
    # a tag where upstream has one and to a commit otherwise; the registry in
    # home/h82/agents/pinned-skills-pin.nix records the revision each must
    # resolve to, and the pinned-skills check compares it with flake.lock.
    anthropic-skills = {
      url = "github:anthropics/skills/c82f95bc9d46711013adb11f692bcd915f559ce0";
      flake = false;
    };
    modern-web-guidance = {
      url = "github:GoogleChrome/modern-web-guidance/v1.0.5";
      flake = false;
    };
    vercel-agent-skills = {
      url = "github:vercel-labs/agent-skills/agent-skills-18e8440f8e9eebe072fe1617bf19af957e942a97";
      flake = false;
    };
    expo-skills = {
      url = "github:expo/skills/759923e0f388dbdab41d014a47fbf87a74bf6621";
      flake = false;
    };
    playwright-best-practices-skill = {
      url = "github:currents-dev/playwright-best-practices-skill/0b75b5835a87de1fdd202ba965f3bc5a27738fdf";
      flake = false;
    };
    ux-writing-skill = {
      url = "github:content-designer/ux-writing-skill/v1.5.0";
      flake = false;
    };
    kergoth-dotfiles = {
      url = "github:kergoth/dotfiles/aa4333fce85b8a971ae2b3ffefc0da64f05c1d30";
      flake = false;
    };
    caldo-skills = {
      url = "github:caldoai/skills/d5b68dace378219890d821adb3685538e2c69b04";
      flake = false;
    };
    # The 2.0.0 tag nests a second copy of the skill inside itself.
    swiftui-pro-skill = {
      url = "github:twostraws/SwiftUI-Agent-Skill/f2920b63995263f57b3e198674e89a602efba6d2";
      flake = false;
    };
    dimillian-skills = {
      url = "github:Dimillian/Skills/05ba982bfeb0d77d3c97d4542b0ee15034d05f84";
      flake = false;
    };
    chrisbanes-skills = {
      url = "github:chrisbanes/skills/2026.12.28";
      flake = false;
    };
    android-skills = {
      url = "github:android/skills/v1.0.29";
      flake = false;
    };
    impeccable = {
      url = "github:pbakaus/impeccable/skill-v4.13.20";
      flake = false;
    };
  };

  outputs =
    inputs@{ nixpkgs, ... }:
    let
      inherit (nixpkgs) lib;
      linux = "x86_64-linux";
      darwin = "aarch64-darwin";
      linuxPkgs = import nixpkgs {
        system = linux;
        config.allowUnfree = true;
      };
      darwinPkgs = import nixpkgs { system = darwin; };
      hosts = import ./lib/hosts.nix { inherit lib; } ./hosts;
      vmChecks = import ./tests/vm-checks.nix {
        pkgs = linuxPkgs;
        inherit inputs;
      };
      linuxChecks = import ./tests/linux-checks.nix {
        pkgs = linuxPkgs;
        inherit inputs vmChecks;
      };
    in
    {
      nixosConfigurations = hosts.variantsOf (import ./lib/nixos-host.nix {
        inherit inputs;
      }) hosts.nixos;
      darwinConfigurations = hosts.variantsOf (import ./lib/darwin-host.nix {
        inherit inputs;
      }) hosts.darwin;

      packages.${linux} = import ./packages {
        pkgs = linuxPkgs;
        inherit inputs;
      };
      packages.${darwin} = import ./packages {
        pkgs = darwinPkgs;
        inherit inputs;
      };
      checks.${linux} = linuxChecks.checks;
      checks.${darwin} = import ./tests/darwin-checks.nix {
        pkgs = darwinPkgs;
        inherit inputs;
      };

      # Keep KVM tests out of nix flake check while supporting nix build .#vmChecks.<name>.
      legacyPackages.${linux} = {
        vmChecks = vmChecks // {
          all = linuxPkgs.linkFarm "vm-checks" vmChecks;
        };
        checkShards = linuxChecks.shards;
      };

      formatter.${linux} = linuxPkgs.nixfmt-tree;
      devShells.${linux} = {
        agent-check = linuxPkgs.mkShell (import ./packages/agent-check.nix { pkgs = linuxPkgs; });
        default = linuxPkgs.mkShell {
          packages = with linuxPkgs; [
            age
            sops
            gnupg
            git
            nixfmt
            libsecret
            shellcheck
            python3
            yubikey-manager
          ];
        };
      };
      devShells.${darwin}.agent-check = darwinPkgs.mkShell (
        import ./packages/agent-check.nix {
          pkgs = darwinPkgs;
        }
      );
    };
}
