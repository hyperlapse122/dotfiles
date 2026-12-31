# Renders a harness's per-role model sheet with the role names the pstack
# skills read. `# defaults: 3` is the setup version poteto-mode looks for.
{
  source,
  defaultModel,
  featureModel,
  bugFixModel ? defaultModel,
  perfIssueModel ? defaultModel,
  hillclimbModel ? defaultModel,
  swarmModel ? defaultModel,
  panel,
  notes,
}:
let
  panelModels = builtins.concatStringsSep ", " panel;
in
''
  # pstack model configuration

  One line per role, overriding the model a pstack skill names. ${notes} The dotfiles declare this sheet in `home/h82/agents/pstack/${source}`: to change a role, edit that file and rebuild. `setup-pstack` must not write it.

  # defaults: 3
  feature, refactoring: ${featureModel}
  bug-fix: ${bugFixModel}
  perf-issue: ${perfIssueModel}
  hillclimb: ${hillclimbModel}
  judgment and prose: ${defaultModel}
  arena runners: ${panelModels}
  arena cross-judge pool: ${panelModels}
  swarm workers: ${swarmModel}
  interrogate reviewers: ${panelModels}
''
