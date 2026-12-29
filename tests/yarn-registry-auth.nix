{ pkgs }:
let
  plugin = dir: import ../packages/yarn-registry-auth.nix { inherit pkgs dir; };
  # Deliberately public fake tokens, one value per host and use.
  tokens = pkgs.runCommand "fake-package-tokens" { } ''
    mkdir $out
    for host in github gitlab jpi; do
      echo "FAKE-$host" > "$out/''${host}_token"
      echo "FAKE-$host-package" > "$out/''${host}_package_token"
      echo "FAKE-$host-container" > "$out/''${host}_container_token"
    done
  '';
  badTokens = pkgs.runCommand "fake-bad-tokens" { } ''
    mkdir $out
    : > $out/github_package_token
    printf 'FAKE\nsplit' > $out/gitlab_package_token
  '';
in
pkgs.runCommand "yarn-registry-auth-tests"
  {
    nativeBuildInputs = [
      pkgs.nodejs
      pkgs.openssl
    ];
    YARN = pkgs.lib.getExe pkgs.yarn-berry;
    PLUGIN = plugin tokens;
    PLUGIN_NO_TOKENS = plugin "/nonexistent/cli-auth";
    PLUGIN_BAD_TOKENS = plugin badTokens;
    __darwinAllowLocalNetworking = true;
  }
  ''
    export CERT=$TMPDIR/cert.pem KEY=$TMPDIR/key.pem
    openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes \
      -keyout "$KEY" -out "$CERT" -days 3650 -subj /CN=localhost
    node ${./yarn-registry-auth.js}
    touch $out
  ''
