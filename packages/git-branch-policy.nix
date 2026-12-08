{ pkgs }:

# Imported by the git module that configures the hook and by the check that runs
# it, so the hook names the same artifact the check exercises.
pkgs.writeShellApplication {
  name = "git-branch-policy";
  runtimeInputs = [ pkgs.git ];
  text = builtins.readFile ../scripts/git-branch-policy;
}
