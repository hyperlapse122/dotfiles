{ pkgs }:
# nixpkgs puts krunkit on Colima's PATH for the krunkit VM type only, and
# krunkit does not build on macOS. The vz VM type needs no krunkit, so mark it
# unavailable and nixpkgs leaves it out.
pkgs.colima.override {
  krunkit = pkgs.krunkit.overrideAttrs (old: {
    meta = old.meta // {
      platforms = [ ];
    };
  });
}
