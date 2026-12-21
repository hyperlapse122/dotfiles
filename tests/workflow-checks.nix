{
  pkgs,
}:
{
  update-dependencies-reconcile =
    pkgs.runCommand "update-dependencies-reconcile-tests"
      {
        nativeBuildInputs = [
          pkgs.actionlint
          pkgs.git
          pkgs.jq
          pkgs.yq-go
          pkgs.gawk
          pkgs.python3
        ];
      }
      ''
        export HOME=$TMPDIR
        export PYTHONDONTWRITEBYTECODE=1
        actionlint -shellcheck= -pyflakes= ${../.github/workflows/update-dependencies.yml}
        bash ${./update-dependencies-reconcile.sh} \
          ${../.github/workflows/update-dependencies.yml} \
          ${../.gitignore} \
          ${../scripts/ci-update-publish} \
          ${../scripts/ci-update-verify} \
          ${../scripts/ci-update-report} \
          ${./update-workflow.py}
        touch $out
      '';
  ci-workflow-tooling =
    pkgs.runCommand "ci-workflow-tooling-tests"
      {
        nativeBuildInputs = [
          pkgs.actionlint
          pkgs.git
          (pkgs.python3.withPackages (p: [ p.pyyaml ]))
        ];
      }
      ''
        # GitHub reports an invalid concurrency or if expression only
        # when the workflow runs.
        actionlint -shellcheck= -pyflakes= ${../.github/workflows/check.yml}
        bash ${./check-workflow-tooling.sh} ${../.github/workflows/check.yml}
        touch $out
      '';

}
