{
  config,
  lib,
  pkgs,
  ...
}:
let
  isDarwin = config.my.kind == "darwin";
  flutter = import ../../../packages/flutter.nix {
    inherit pkgs;
    androidSdk = import ../../../packages/android-sdk.nix { inherit pkgs; };
    javaHome = config.programs.java.package.home;
    chromeExecutable = import ./chrome-executable.nix { inherit config pkgs; };
  };
in
{
  home.packages = [ flutter ] ++ lib.optionals isDarwin [ pkgs.cocoapods ];
}
