{ pkgs }:

pkgs.writeScriptBin "publish-cli-auth" ''
  #!${pkgs.python3}/bin/python3
  ${builtins.replaceStrings [ "@NPM_REGISTRIES@" ] [ "${../modules/shared/npm-registries.json}" ] (
    builtins.readFile ../scripts/publish-cli-auth
  )}
''
