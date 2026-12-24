{
  path,
  defaultModel,
  featureModel,
  strongestModel ? defaultModel,
  bugFixModel ? defaultModel,
  perfIssueModel ? defaultModel,
  hillclimbModel ? defaultModel,
  swarmModel ? defaultModel,
  thermosModel ? defaultModel,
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
    bug-fix: ${bugFixModel}
    perf-issue: ${perfIssueModel}
    hillclimb: ${hillclimbModel}
    judgment and prose: ${defaultModel}
    strongest judgment: ${strongestModel}
    arena runners: ${panelModels}
    arena cross-judge pool: ${panelModels}
    swarm workers: ${swarmModel}
    interrogate reviewers: ${panelModels}
    thermos reviewers: ${thermosModel}
    no-comments reviewer: ${defaultModel}

    default effort: ${defaultEffort}
  '';
in
{
  inherit path models;
  text = models + "session hook: ${sessionHook}\n" + footer;
}
