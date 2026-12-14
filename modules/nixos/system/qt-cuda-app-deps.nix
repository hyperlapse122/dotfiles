{
  config,
  lib,
  pkgs,
  ...
}:
let
  cudaPackages = pkgs.cudaPackages_12;

  cudaComponents = with cudaPackages; [
    cuda_nvcc
    cuda_cudart
    cccl
    libcublas
    libcufft
    libcurand
  ];

  cudaToolkit = pkgs.symlinkJoin {
    name = "cuda-toolkit-${cudaPackages.cudaMajorMinorVersion}";
    paths = lib.concatMap (
      component:
      map (name: lib.getOutput name component) (
        lib.intersectLists component.outputs [
          "out"
          "include"
          "lib"
        ]
      )
    ) cudaComponents;
    postBuild = ''
      ln -s lib $out/lib64
    '';
  };
in
{
  # A vendor-bundled Qt 6 and CUDA 12 application builds with qmake outside any
  # Nix devShell, because its repository is shared with Ubuntu users and
  # hard-codes /usr/local/cuda. The host therefore supplies what Ubuntu would:
  # the system libraries the bundled FHS shared libraries need, gathered in the
  # nix-ld library directory; a qmake that sees Qt Bluetooth; and, on CUDA
  # hosts, a CUDA 12 toolkit at /usr/local/cuda, since nixpkgs' default CUDA
  # is 13. Only FHS-loader binaries read that directory through nix-ld. A
  # program linked by the system gcc uses Nix glibc's loader, so its build
  # needs -rpath-link and its run needs LD_LIBRARY_PATH pointing there.
  programs.nix-ld.libraries =
    with pkgs;
    [
      libglvnd
      (libjpeg_turbo.override { enableJpeg8 = true; })
      libpng
      libtiff
      libwebp
      libavif
      lz4
      libusb1
    ]
    ++ lib.optionals config.my.cuda.enable cudaComponents;

  environment.systemPackages = [
    (lib.hiPrio (pkgs.qt6.env "qt6-bluetooth" [ pkgs.qt6.qtconnectivity ]))
  ];

  systemd.tmpfiles.rules = lib.optional config.my.cuda.enable "L+ /usr/local/cuda - - - - ${cudaToolkit}";

  environment.variables = lib.mkIf config.my.cuda.enable { CUDA_PATH = "/usr/local/cuda"; };
}
