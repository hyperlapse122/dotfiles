{
  config,
  lib,
  pkgs,
  ...
}:
{
  # Yarn matches registry URLs exactly, so a token list cannot cover GitLab's
  # per-group and per-project endpoints.
  home.file.".yarnrc.yml".text = lib.generators.toYAML { } {
    plugins = [
      {
        path = "${import ../../../packages/yarn-registry-auth.nix {
          inherit pkgs;
          dir = import ../security/cli-auth-directory.nix config.my;
        }}";
        spec = "plugin-registry-auth";
      }
    ];
  };
}
