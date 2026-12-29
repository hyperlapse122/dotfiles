{ lib, hostKind, ... }:
{
  imports = [
    ./android.nix
    ./containers.nix
    ./cpp.nix
    ./decide.nix
    ./dotnet.nix
    ./flutter.nix
    ./ghq.nix
    ./git.nix
    ./kubernetes.nix
    ./rust.nix
    ./simlock.nix
    ./swift.nix
    ./tool-environment.nix
    ./vscodium.nix
    ./yarn.nix
  ]
  ++ lib.optionals (hostKind != "darwin") [ ./renode.nix ]
  ++ lib.optionals (hostKind == "darwin") [
    ./ollama-darwin.nix
  ];
}
