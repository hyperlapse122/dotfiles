{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.my.sccache;
in
lib.mkIf cfg.enable {
  home.packages = [ pkgs.sccache ];
  home.sessionVariables = {
    SCCACHE_DIR = "${config.home.homeDirectory}/${cfg.cacheDir}";
    SCCACHE_CACHE_SIZE = "${toString cfg.cacheSizeGiB}G";
  };
}
