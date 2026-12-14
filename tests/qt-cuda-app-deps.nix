/*
  Check interface:

    import ./tests/qt-cuda-app-deps.nix { inherit pkgs self; }

  Asserts that every configuration `tests/lib/configurations.nix` yields
  carries the host pieces a vendor-bundled Qt 6 and CUDA 12 qmake application
  needs outside a Nix devShell. Every assertion reads built output rather than
  the option lists it derives from:

  - the system path's share/nix-ld/lib, which is NIX_LD_LIBRARY_PATH, resolves
    every system soname the bundled libraries name, including libjpeg.so.8;
  - the system path's bin/qmake and bin/qmake6 both report a Qt Bluetooth
    module, and qmake accepts a project that declares `QT += bluetooth`;
  - where `my.cuda.enable` is on, the nix-ld path also resolves the CUDA 12
    runtime sonames, built /etc/tmpfiles.d/00-nixos.conf links /usr/local/cuda
    to a tree with an executable bin/nvcc, include/cuda_runtime.h, and
    lib64/libcudart.so.12, and set-environment exports CUDA_PATH;
  - where it is off, none of those CUDA pieces exist.

  The soname lists are this check's own literals, taken from the DT_NEEDED
  entries of the application's bundled libraries, so a dropped provider in the
  module cannot silently shrink what is asserted.

  The builder collects every failure instead of exiting at the first, so one
  red build names every missing item across every configuration.

  It cannot see whether the application links or runs on hardware; confirm
  that there.
*/
{ pkgs, self }:
let
  inherit (pkgs.lib) concatMapStrings escapeShellArg;

  esc = value: escapeShellArg (toString value);

  configurations = import ./lib/configurations.nix { inherit pkgs self; };
  cuda = configurations.withTrait "my.cuda.enable" (config: config.my.cuda.enable);

  sonames = [
    "libEGL.so.1"
    "libGLESv2.so.2"
    "libGLX.so.0"
    "libOpenGL.so.0"
    "libjpeg.so.8"
    "libturbojpeg.so.0"
    "libpng16.so.16"
    "libtiff.so.6"
    "libwebp.so.7"
    "libwebpmux.so.3"
    "libwebpdemux.so.2"
    "libavif.so.16"
    "liblz4.so.1"
    "libusb-1.0.so.0"
  ];

  cudaSonames = [
    "libcudart.so.12"
    "libcublas.so.12"
    "libcublasLt.so.12"
    "libcufft.so.11"
    "libcurand.so.10"
  ];

  mkPaths = config: rec {
    libDir = "${config.system.path}/share/nix-ld/lib";
    sysPath = config.system.path;
    setEnv = "${config.system.build.etc}/etc/set-environment";
    tmpfiles = "${config.system.build.etc}/etc/tmpfiles.d/00-nixos.conf";
  };

  checkCommon =
    entry:
    let
      inherit (entry) name config;
      p = mkPaths config;
    in
    ''
      host=${esc name}
      ${concatMapStrings (soname: ''
        if [ ! -e ${esc "${p.libDir}/${soname}"} ]; then
          echo "$host: nix-ld library path lacks "${esc soname} >&2
          failed=1
        fi
      '') sonames}
      for q in qmake qmake6; do
        if [ ! -x ${esc p.sysPath}/bin/$q ]; then
          echo "$host: system path lacks an executable bin/$q" >&2
          failed=1
          continue
        fi
        archdata=$(${esc p.sysPath}/bin/$q -query QT_INSTALL_ARCHDATA)
        if [ ! -e "$archdata/mkspecs/modules/qt_lib_bluetooth.pri" ]; then
          echo "$host: $q sees no Qt Bluetooth module under '$archdata'" >&2
          failed=1
        fi
      done
      mkdir -p "proj-$host" && : > "proj-$host/a.cpp"
      printf 'QT += bluetooth\nSOURCES += a.cpp\n' > "proj-$host/a.pro"
      if ! (cd "proj-$host" && ${esc p.sysPath}/bin/qmake a.pro) >qmake.log 2>&1; then
        echo "$host: qmake rejects a project with QT += bluetooth" >&2
        cat qmake.log >&2
        failed=1
      fi
    '';

  checkCudaOn =
    entry:
    let
      inherit (entry) name config;
      p = mkPaths config;
    in
    ''
      host=${esc name}
      ${concatMapStrings (soname: ''
        if [ ! -e ${esc "${p.libDir}/${soname}"} ]; then
          echo "$host: nix-ld library path lacks "${esc soname} >&2
          failed=1
        fi
      '') cudaSonames}
      if [ ! -e ${esc p.tmpfiles} ]; then
        echo "$host: built /etc lacks tmpfiles.d/00-nixos.conf" >&2
        failed=1
      else
        toolkit=$(awk '$1 == "L+" && $2 == "/usr/local/cuda" { print $NF }' ${esc p.tmpfiles})
        case $toolkit in
          /nix/store/*)
            [ -x "$toolkit/bin/nvcc" ] || { echo "$host: $toolkit/bin/nvcc is not executable" >&2; failed=1; }
            [ -e "$toolkit/include/cuda_runtime.h" ] || { echo "$host: $toolkit lacks include/cuda_runtime.h" >&2; failed=1; }
            [ -e "$toolkit/lib64/libcudart.so.12" ] || { echo "$host: $toolkit lacks lib64/libcudart.so.12" >&2; failed=1; }
            ;;
          *)
            echo "$host: tmpfiles.d/00-nixos.conf does not link /usr/local/cuda to a store path (got '$toolkit')" >&2
            failed=1
            ;;
        esac
      fi
      if ! grep -Fxq 'export CUDA_PATH="/usr/local/cuda"' ${esc p.setEnv}; then
        echo "$host: set-environment does not export CUDA_PATH" >&2
        failed=1
      fi
    '';

  checkCudaOff =
    entry:
    let
      inherit (entry) name config;
      p = mkPaths config;
    in
    ''
      host=${esc name}
      ${concatMapStrings (soname: ''
        if [ -e ${esc "${p.libDir}/${soname}"} ]; then
          echo "$host: CUDA is off but nix-ld library path carries "${esc soname} >&2
          failed=1
        fi
      '') cudaSonames}
      if grep -Fq /usr/local/cuda ${esc p.tmpfiles}; then
        echo "$host: CUDA is off but tmpfiles.d links /usr/local/cuda" >&2
        failed=1
      fi
      if grep -Eq '^export CUDA_PATH=' ${esc p.setEnv}; then
        echo "$host: CUDA is off but set-environment exports a CUDA variable" >&2
        failed=1
      fi
    '';
in
pkgs.runCommand "qt-cuda-app-deps-tests"
  {
    nativeBuildInputs = [
      pkgs.gnugrep
      pkgs.gawk
      pkgs.gcc
      pkgs.gnused
    ];
  }
  ''
    set -x
    export HOME="$TMPDIR"
    ${configurations.guard}
    ${cuda.guard}
    failed=0
    ${concatMapStrings checkCommon configurations.entries}
    ${concatMapStrings checkCudaOn cuda.enabled}
    ${concatMapStrings checkCudaOff cuda.disabled}
    if [ "$failed" != 0 ]; then
      exit 1
    fi
    touch $out
  ''
