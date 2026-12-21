{ pkgs }:
let
  panel = "gpt-6.3-astra, gpt-6.2-sol, gpt-6.1-terra, gpt-6-luna";
  models = ''
    # pstack model configuration

    feature, refactoring: gpt-6.2-sol
    bug-fix: gpt-6.3-astra
    perf-issue: gpt-6.3-astra
    hillclimb: gpt-6.3-astra
    judgment and prose: gpt-6.3-astra
    strongest judgment: gpt-6.3-astra
    arena runners: ${panel}
    arena cross-judge pool: ${panel}
    swarm workers: gpt-6.2-sol
    interrogate reviewers: ${panel}
    thermos reviewers: gpt-6.3-astra
    no-comments reviewer: gpt-6.3-astra

    default effort: session
  '';
in
{
  sheet = models + "session hook: on\n";
  template = pkgs.writeText "instructions.md.tmpl" ''
    ${builtins.readFile ./instructions.md.tmpl}{{- if .codex }}

    ${models}{{- end }}
  '';
}
