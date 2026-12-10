/*
  The speech models and the audio runtime T3 Code would otherwise download
  from its own Settings page, as store paths.

  Pressing T3 Code's "Download" button only fetches these files into
  `$T3CODE_HOME/userdata/speech` and records a `.verified` digest beside each
  model. The application treats a model as installed whenever the file is
  present at the right size, and the runtime whenever its library and its
  `.t3-complete` marker are present, so a path this repository places there is
  installed without the button and without a download on first use. The one
  thing the application still does itself is hash a model the first time it
  loads it, to write that `.verified` file.

  Two facts make this host-specific rather than global: the audio runtime is a
  per-platform archive, and a host may choose a different model. `runtime`
  picks this platform's archive, and `model` throws for an id the catalog does
  not carry instead of silently downloading nothing.

  The catalog itself is `t3code-speech-release.json` beside this file: the
  release's own table of repositories, revisions, filenames, and digests, in
  the shape `scripts/t3code-speech-catalog` prints it. Refresh it from the
  pinned release with `nix run .#t3code-speech-catalog`, which the scheduled
  dependency update runs whenever the version moves. A model whose digest
  changes upstream then fails here at build time rather than in the
  application's verifier.
*/
{ pkgs }:
let
  inherit (pkgs) lib;

  platform = pkgs.stdenv.hostPlatform;

  # The application builds its runtime directory and its download URL from
  # Node's `process.platform` and `process.arch`, not from a Nix system.
  os = if platform.isDarwin then "darwin" else "linux";
  arch = if platform.isAarch64 then "arm64" else "x64";
  runtimeKey = "${os}-${arch}";

  release = builtins.fromJSON (builtins.readFile ./t3code-speech-release.json);
  inherit (release) runtimes;

  # The release tag, which also names the directory the application expects:
  # `speech/runtime/audio-cpp-<tag>-<platform>-<arch>`.
  inherit (release) runtimeVersion;

  entry =
    id:
    release.models.${id} or (throw ''
      T3 Code speech model "${id}" is not in packages/t3code-speech-release.json.
      Refresh that file with `nix run .#t3code-speech-catalog` if the release moved,
      or pick an id the catalog carries.'');

  # The application stores every model flat, under the base name of the
  # catalog's filename, even where the catalog nests it in a directory.
  modelFileName = id: baseNameOf (entry id).filename;

  model =
    id:
    let
      model = entry id;
    in
    pkgs.fetchurl {
      # The catalog nests a model in a directory of its repository, so the URL
      # keeps the whole filename while the store file keeps the base name.
      url = "https://huggingface.co/${model.repository}/resolve/${model.revision}/${model.filename}";
      name = baseNameOf model.filename;
      inherit (model) hash;
    };

  runtime =
    let
      chosen =
        runtimes.${runtimeKey}
          or (throw "T3 Code has no local speech runtime for ${runtimeKey}, so packages/t3code-speech.nix cannot provide one.");
    in
    pkgs.stdenvNoCC.mkDerivation {
      pname = "audio-cpp";
      version = runtimeVersion;

      src = pkgs.fetchurl {
        url = "https://github.com/pingdotgg/audio.cpp/releases/download/${runtimeVersion}/audio-${runtimeVersion}-lib-${chosen.asset}";
        inherit (chosen) hash;
      };

      nativeBuildInputs = [
        pkgs.gnutar
        pkgs.gzip
      ];

      dontConfigure = true;
      dontBuild = true;
      # The archive unpacks into several top-level directories rather than one
      # tree, so it is extracted into the output instead of the build directory.
      dontUnpack = true;
      # The archive holds a signed macOS library; patching it would void the
      # signature and the application loads it as-is.
      dontFixup = true;

      installPhase = ''
        runHook preInstall
        mkdir -p $out
        tar -xf $src -C $out
        test -f "$out/${chosen.library}"
        # The application's own extraction writes this marker with the release
        # tag, and it treats the runtime as installed only when the marker and
        # the library are both there.
        printf '%s' '${runtimeVersion}' >$out/.t3-complete
        runHook postInstall
      '';
    };
in
{
  inherit
    model
    modelFileName
    release
    runtime
    runtimeKey
    runtimeVersion
    ;

  # The directory name the application looks for under `speech/runtime`.
  runtimeName = "audio-cpp-${runtimeVersion}-${runtimeKey}";
}
