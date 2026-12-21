{
  path,
  defaultModel,
  featureModel,
  strongestModel ? defaultModel,
  swarmModel ? defaultModel,
  panel,
  defaultEffort ? "session",
  sessionHook ? "on",
  prefix ? "",
  footer ? "",
}:
let
  panelModels = builtins.concatStringsSep ", " panel;
  models = ''
    # pstack model configuration

    ${prefix}feature, refactoring: ${featureModel}
    bug-fix: ${defaultModel}
    perf-issue: ${defaultModel}
    hillclimb: ${defaultModel}
    judgment and prose: ${defaultModel}
    strongest judgment: ${strongestModel}
    arena runners: ${panelModels}
    arena cross-judge pool: ${panelModels}
    swarm workers: ${swarmModel}
    interrogate reviewers: ${panelModels}
    thermos reviewers: ${defaultModel}
    no-comments reviewer: ${defaultModel}

    default effort: ${defaultEffort}
  '';
in
{
  inherit path models;
  text = models + "session hook: ${sessionHook}\n" + footer;
}
