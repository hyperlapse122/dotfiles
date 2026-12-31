{
  config,
  lib,
  pkgs,
  ...
}:
let
  # NixOS has no /usr/include or /usr/lib, so host builds find OpenSSL through
  # pkg-config, whose store paths also give the linker an rpath. A wrapper keeps
  # the path out of the session environment, where a dev shell would inherit it,
  # and a project's own PKG_CONFIG_PATH is searched first.
  pkgConfigWithOpenssl = pkgs.symlinkJoin {
    name = "pkg-config-with-openssl";
    paths = [ pkgs.pkg-config ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram $out/bin/pkg-config \
        --suffix PKG_CONFIG_PATH : ${lib.getDev pkgs.openssl}/lib/pkgconfig
    '';
  };
in
{
  # GCC provides cc and c++. Only the clang-tools (clangd, clang-format,
  # clang-tidy) come from LLVM, because the
  # clang wrapper would collide with GCC's cc. Take priority over Swift 6.4's
  # bundled lib/libclang.so when a profile links /lib; both toolchains resolve
  # ../lib relative to their own store paths.
  home.packages = with pkgs; [
    (if config.my.kind == "darwin" then pkg-config else pkgConfigWithOpenssl)
    (lib.hiPrio clang-tools)
    cmake
    gcc
    gdb
    gnumake
    vcpkg
    ninja
  ];
}
