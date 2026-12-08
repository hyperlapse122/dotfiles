{ config, pkgs, ... }:
let
  gitBranchPolicy = import ../../../packages/git-branch-policy.nix { inherit pkgs; };
in
{
  home.packages = [
    pkgs.git-trim
    gitBranchPolicy
  ];

  xdg.dataFile."gh/extensions/gh-stack/gh-stack" = {
    source = "${pkgs.gh-stack}/bin/gh-stack";
    force = true;
  };

  programs.git = {
    enable = true;
    lfs.enable = true;
    signing = {
      key = config.my.user.gpgKey;
      signByDefault = true;
    };
    settings = {
      user.name = "Joosung Park";
      user.email = "iam@h82.dev";
      core.autocrlf = "input";
      core.longpaths = true;
      gpg.format = "openpgp";
      init.defaultBranch = "main";
      pull.rebase = true;
      push.autoSetupRemote = true;
      push.recurseSubmodules = "check";
      tag.gpgSign = true;
      # Upstream defaults to merged:origin, which also deletes merged branches
      # on the remote, and to detaching a checkout whose merged branch it
      # deletes, which rewrites HEAD in linked worktrees.
      trim.delete = "merged-local";
      trim.detach = false;
      # A user-scope config hook rather than a file in each repository's
      # hooks directory: it applies to every clone, and it still runs when a
      # tool neutralizes hookdir hooks with `-c core.hooksPath=/dev/null`.
      # `tests/git-branch-policy.nix` runs real pushes and commits against them.
      hook."branch-name-policy-push" = {
        event = "pre-push";
        command = "${gitBranchPolicy}/bin/git-branch-policy pre-push";
      };
      hook."branch-name-policy-commit" = {
        event = "pre-commit";
        command = "${gitBranchPolicy}/bin/git-branch-policy pre-commit";
      };

      gpg.program =
        if config.my.kind == "darwin" then
          "${(import ../../../packages/gpg-tools.nix { inherit pkgs; }).gitGpg}/bin/gpg-git"
        else
          "${pkgs.gnupg}/bin/gpg";

      "credential.https://gist.github.com" = {
        helper = [
          ""
          "!${pkgs.gh}/bin/gh auth git-credential"
        ];
      };
      "credential.https://github.com" = {
        helper = [
          ""
          "!${pkgs.gh}/bin/gh auth git-credential"
        ];
      };
      "credential.https://gitlab.com" = {
        helper = [
          ""
          "!${pkgs.glab}/bin/glab auth git-credential"
        ];
      };
      "credential.https://git.jpi.app" = {
        helper = [
          ""
          "!${pkgs.glab}/bin/glab auth git-credential"
        ];
      };
    };
  };
}
