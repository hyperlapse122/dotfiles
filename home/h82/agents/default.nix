{
  config,
  pkgs,
  inputs,
  ...
}:
{
  home.packages = [
    (import ../../../packages/ant.nix { inherit pkgs; })
    (import ../../../packages/agent-browser.nix { inherit pkgs; })
    (import ../../../packages/ctx7.nix { inherit pkgs; })
    (import ./firecrawl-server.nix { inherit config pkgs; }).package
    (import ../../../packages/impeccable.nix { inherit pkgs inputs; })
  ];
  imports = [
    ./agent-check.nix
    ./agent-plugins.nix
    ./claude.nix
    ./community-skills.nix
    ./fff.nix
    ./opencode.nix
    ./pi.nix
    ./official-skills.nix
    ./instructions
    ./korean-skills.nix
    ./pinned-skills.nix
    ./skills.nix
    ./tanstack-intent.nix
    ./tokscale.nix
    ./xcode-skills.nix
  ];
}
