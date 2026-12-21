let
  pin = (import ../agent-plugin-pins.nix).pstack;
  installation = {
    inherit (pin) plugin marketplace;
    input = "pstack-plugin";
    version = builtins.substring (builtins.stringLength pin.tagPrefix) (-1) pin.tag;
    id = "${pin.plugin}@${pin.marketplace}";
  };
  piPath = ".local/share/agent-plugins/pi-pstack";
in
{
  claude = {
    sheet = import ./claude.nix;
    inherit installation;
  };
  codex = {
    sheet = import ./codex.nix;
    inherit installation;
  };
  pi = {
    sheet = import ./pi.nix;
    installation = installation // {
      path = piPath;
      package = "~/${piPath}/";
      legacyPrefix = "git:github.com/${pin.upstream}";
    };
  };
}
