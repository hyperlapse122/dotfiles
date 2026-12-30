{
  config,
  lib,
  pkgs,
  ...
}:
let
  isDarwin = config.my.kind == "darwin";
  flutter = import ./flutter-package.nix { inherit config pkgs; };
in
{
  home.packages = [ flutter ] ++ lib.optionals isDarwin [ pkgs.cocoapods ];
}
