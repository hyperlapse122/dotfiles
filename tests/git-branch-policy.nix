/*
  Check interface:

    import ./tests/git-branch-policy.nix { inherit pkgs self; }

  Runs the packaged `git-branch-policy` against real pushes and commits, for
  user `h82` on every Home Manager user `tests/lib/configurations.nix` yields
  (NixOS hosts, bootstrap outputs included). Per configuration:

  - home.path carries bin/git-branch-policy.
  - the materialized home-files/.config/git/config wires one hook per event,
    branch-name-policy-push and branch-name-policy-commit, each naming that
    same binary with its subcommand.
  - with that config installed at $XDG_CONFIG_HOME/git/config, a conforming new
    branch is pushed, and a nonconforming one is refused with the remote left
    untouched and a message naming the branch and a rename command.
  - a branch that already exists on the remote is pushed, so an update is never
    refused, and its deletion passes.
  - a tag, a detached HEAD pushed as refs/heads/, and refs outside heads/ pass.
  - `hook.branch-name-policy-push.enabled=false` in the repository, or
    `hook.pre-push.enabled=false` for one push, disables the refusal.
  - a commit on a nonconforming branch with no remote counterpart warns and
    still succeeds, and prints nothing for a conforming branch, a branch that
    exists on the remote, or a detached HEAD.

  The grammar's accepted and refused names are asserted through the hook, not by
  matching config text, so a change to either side of the table fails here. The
  hook reads git's stdin, so a refusal that names the branch proves the ref
  mapping, while the remote's own ref list proves nothing landed.

  Every lookup carries an `or` fallback so a mutation that removes a declaration
  reaches the builder as a failing assertion rather than an evaluation error.
  Each configuration runs in a subshell and records failures in a file, so one
  red build names every broken assertion across every configuration.
*/
{
  pkgs,
  self,
}:
let
  inherit (pkgs) lib;

  configurations = import ./lib/configurations.nix { inherit pkgs self; };

  policy = import ../packages/git-branch-policy.nix { inherit pkgs; };

  esc = value: lib.escapeShellArg (toString value);

  assertEntry =
    entry:
    let
      homePath = entry.user.home.path or "";
      gitConfig =
        if (entry.user.home-files or null) != null then
          "${entry.user.home-files}/.config/git/config"
        else
          "";
    in
    ''
      checkHost ${esc entry.name} ${esc homePath} ${esc gitConfig} ${esc "${policy}/bin/git-branch-policy"}
    '';
in
pkgs.runCommand "git-branch-policy-tests"
  {
    nativeBuildInputs = [
      pkgs.git
      policy
    ];
  }
  ''
    ${configurations.guard}
    failures=$PWD/failures
    : > "$failures"

    checkHost() (
      host=$1 homePath=$2 gitConfig=$3 policyCommand=$4
      fail() { echo "$host: $*" >> "$failures"; }

      binary=$homePath/bin/git-branch-policy
      if [ -z "$homePath" ] || [ ! -x "$binary" ]; then
        fail "git-branch-policy is not in home.path"
        exit
      fi
      if [ -z "$gitConfig" ] || [ ! -f "$gitConfig" ]; then
        fail "home-manager renders no git/config"
        exit
      fi

      pushCommand=$(git config --file "$gitConfig" --get hook.branch-name-policy-push.command || true)
      [ "$pushCommand" = "$policyCommand pre-push" ] ||
        fail "rendered config wires the push hook to '$pushCommand'"
      commitCommand=$(git config --file "$gitConfig" --get hook.branch-name-policy-commit.command || true)
      [ "$commitCommand" = "$policyCommand pre-commit" ] ||
        fail "rendered config wires the commit hook to '$commitCommand'"
      pushEvent=$(git config --file "$gitConfig" --get hook.branch-name-policy-push.event || true)
      [ "$pushEvent" = pre-push ] || fail "push hook is wired to '$pushEvent'"
      commitEvent=$(git config --file "$gitConfig" --get hook.branch-name-policy-commit.event || true)
      [ "$commitEvent" = pre-commit ] || fail "commit hook is wired to '$commitEvent'"

      work=$(mktemp -d)
      export HOME=$work/home
      export XDG_CONFIG_HOME=$HOME/.config
      unset GIT_DIR GIT_WORK_TREE
      mkdir -p "$XDG_CONFIG_HOME/git"
      cp "$gitConfig" "$XDG_CONFIG_HOME/git/config"

      git init -q --bare "$work/origin.git"
      git init -q "$work/clone"
      cd "$work/clone"
      # The rendered config signs commits, and the sandbox has no key. The hook
      # wiring is left exactly as rendered, so the pushes below exercise it.
      git config --local commit.gpgSign false
      git config --local tag.gpgSign false
      git config --local user.name test
      git config --local user.email test@example.invalid
      git remote add origin "$work/origin.git"
      git commit -q --allow-empty -m base
      git push -q origin main

      remote_has() { git --git-dir="$work/origin.git" show-ref --verify --quiet "refs/heads/$1"; }
      new_branch() {
        git switch -q -c "$1" main
        git commit -q --allow-empty -m "$1" 2>/dev/null
      }

      for name in feat/add-x feature/care-ray DeteCT/Human/develop a/b/c/feat/x \
        21-search-metrics issues/52-skills review/testing-coverage work-item-245-poteto \
        archive/rolling-2026-10/feat-x; do
        new_branch "$name"
        git push -q origin "$name" 2>"$work/err" || fail "refused a conforming new branch: $name"
        remote_has "$name" || fail "conforming push of $name created no remote branch"
        git switch -q main
      done

      for name in BadName wt/20261125-092355 feature/CamelCase fix-resolve-open-issues; do
        new_branch "$name"
        if git push -q origin "$name" 2>"$work/err"; then
          fail "pushed a nonconforming new branch: $name"
        fi
        remote_has "$name" && fail "refused push of $name still created the remote branch"
        grep -Fq "$name" "$work/err" || fail "refusal does not name the branch: $name"
        grep -Fq 'git branch -m' "$work/err" || fail "refusal offers no rename: $name"
        git switch -q main
        git branch -qD "$name"
      done

      git --git-dir="$work/origin.git" update-ref refs/heads/LegacyName "$(git rev-parse main)"
      new_branch LegacyName
      git push -q origin LegacyName 2>"$work/err" ||
        fail "refused an update to a branch that already exists on the remote"
      git push -q origin --delete LegacyName 2>"$work/err" || fail "refused a deletion"
      git switch -q main

      git tag v9 main
      git push -q origin v9 2>"$work/err" || fail "refused a tag"
      git switch -q --detach main
      git commit -q --allow-empty -m detached
      git push -q origin HEAD:refs/heads/feat/from-detached 2>"$work/err" ||
        fail "refused a detached HEAD pushed to a conforming name"
      git switch -q main

      new_branch OffLocal
      git config --local hook.branch-name-policy-push.enabled false
      git push -q origin OffLocal 2>"$work/err" || fail "repo-local enabled=false did not disable the hook"
      git config --local --unset hook.branch-name-policy-push.enabled
      git switch -q main
      new_branch OffFlag
      git -c hook.pre-push.enabled=false push -q origin OffFlag 2>"$work/err" ||
        fail "event-level enabled=false did not disable the hook"
      git switch -q main

      git switch -q -c WarnMe main
      if ! git commit -q --allow-empty -m warned 2>"$work/err"; then
        fail "the warning hook refused a commit"
      fi
      grep -Fq WarnMe "$work/err" || fail "no warning for an unpushed nonconforming branch"
      git switch -q main

      git switch -q -c feat/quiet main
      git commit -q --allow-empty -m quiet 2>"$work/err"
      [ -s "$work/err" ] && fail "warned on a conforming branch: $(cat "$work/err")"
      git switch -q main

      git --git-dir="$work/origin.git" update-ref refs/heads/HasRemote "$(git rev-parse main)"
      git fetch -q origin
      git switch -q -c HasRemote origin/HasRemote
      git commit -q --allow-empty -m has-remote 2>"$work/err"
      [ -s "$work/err" ] && fail "warned on a branch that exists on the remote: $(cat "$work/err")"

      git switch -q --detach main
      git commit -q --allow-empty -m detached-commit 2>"$work/err"
      [ -s "$work/err" ] && fail "warned in a detached HEAD: $(cat "$work/err")"

      "$binary" check feat/x DeteCT/Human/develop refs/heads/feat/y >/dev/null ||
        fail "check denied a conforming name"
      if "$binary" check BadName >/dev/null 2>&1; then
        fail "check allowed BadName"
      fi
    )

    ${lib.concatMapStringsSep "\n" assertEntry configurations.userEntries}

    if [ -s "$failures" ]; then
      cat "$failures" >&2
      exit 1
    fi

    touch $out
  ''
