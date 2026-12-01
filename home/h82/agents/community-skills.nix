{ lib, pkgs, ... }:
let
  registry = builtins.fromJSON (builtins.readFile ./community-skills.json);
  build = import ./community-skills-lib.nix { inherit lib pkgs; };
in
{
  my.agentSkills = build registry.skills;
}
