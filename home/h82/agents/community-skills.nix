{ lib, pkgs, ... }:
let
  # The skills the owner has admitted, each pinned to one commit and one hash.
  # Nothing refreshes an entry: it changes only by an explicit edit to the
  # file. See docs/community-skills.md for the fields and the steps.
  registry = builtins.fromJSON (builtins.readFile ./community-skills.json);
  build = import ./community-skills-lib.nix { inherit lib pkgs; };
in
{
  # A skill whose name another skill already uses fails evaluation, because the
  # option holds one directory per name.
  my.agentSkills = build registry.skills;
}
