{ pkgs, inputs }:
let
  inherit (inputs) self;
  configurations = builtins.attrValues self.darwinConfigurations;
  entries = pkgs.lib.mapAttrsToList (name: host: {
    inherit name;
    inherit (host.config.my) kind bootstrap;
    user = host.config.home-manager.users.${host.config.my.user.name};
  }) self.darwinConfigurations;
in
import ./shared-checks.nix { inherit pkgs inputs; }
// {
  codex = import ./codex.nix {
    pkgs = (builtins.head configurations).pkgs;
    inherit self entries;
  };
  agent-unmanaged = import ./agent-unmanaged.nix {
    inherit pkgs entries;
    inherit (self) inputs;
  };
  zsh-prezto = import ./zsh-prezto.nix { inherit pkgs entries; };
  nix-settings = import ./nix-settings.nix {
    inherit pkgs;
    configurations = self.darwinConfigurations;
  };
  darwin-outputs = import ./darwin-outputs.nix {
    inherit pkgs self;
    darwinFixtures = import ./lib/darwin-fixtures.nix { inherit inputs; };
    inherit (self) darwinConfigurations;
  };
}
