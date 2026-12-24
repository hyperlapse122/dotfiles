# Fixtures have no card-encrypted material under secrets/, so production
# decrypts fake secrets built for the fixture's own architecture. Shared by
# the Linux and macOS fixture assemblies.
{ pkgs, ... }:
let
  fakeSecrets = import ./fake-secrets.nix { inherit pkgs; };
in
{
  my.secrets = {
    credentialFiles = {
      git-hosting = "${fakeSecrets}/git-hosting.yaml";
      provider-services = "${fakeSecrets}/provider-services.yaml";
    };
    simlockFile = "${fakeSecrets}/simlock.yaml";
    sshKeyFile = "${fakeSecrets}/ssh.yaml";
  };
}
