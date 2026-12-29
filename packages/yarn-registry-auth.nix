# `dir` holds the published token files, which the plugin reads at run time.
{ pkgs, dir }:

let
  registries = pkgs.lib.mapAttrs (_: registry: {
    inherit (registry) path;
    secret = "${dir}/${registry.token}";
  }) (pkgs.lib.importJSON ../modules/shared/npm-registries.json);
in
pkgs.replaceVars ../scripts/yarn-registry-auth.js {
  REGISTRIES = pkgs.writeText "npm-registries.json" (builtins.toJSON registries);
}
