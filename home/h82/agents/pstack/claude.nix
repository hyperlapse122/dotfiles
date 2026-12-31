# Role choices follow the Artificial Analysis Coding Agent Index v2.1, measured
# in Claude Code and fetched 2026-12-28: index, FrontierCode-AA 2.0,
# Terminal-Bench 4.1, SWE-Atlas-QnA, minutes and API cost per task. The aliases
# resolved to Opus 5.6, Sonnet 5.6, Fable 5.2.
#   opus low       57.5  53.9  58.6  59.9  13.4 min  $1.56  -> feature, swarm, default
#   opus medium    57.6  53.0  62.6  57.3  14.9 min  $1.64  -> bug-fix, perf, hillclimb, panel
#   opus high      58.7  53.7  64.6  57.8  18.2 min  $2.06
#   opus xhigh     59.7  54.5  66.7  58.1  24.3 min  $3.11
#   opus max       59.8  53.2  68.7  57.5  65.2 min  $10.92
#   sonnet medium  50.2  42.8  56.6  51.3  15.4 min  $0.66
#   sonnet high    53.6  51.1  58.1  51.6  17.6 min  $1.00  -> panel
#   sonnet xhigh   57.2  51.2  64.6  55.6  24.1 min  $1.68
#   fable medium   53.0  35.8  59.6  63.7  15.1 min  $2.89  -> panel
#   fable high     58.2  48.7  64.1  61.8  31.3 min  $7.51
# The target is the speed of the Codex sheet, whose Astra and Sol at medium
# score 50.0 and 45.4 in 8.1 and 8.4 min. No Claude row is that fast; opus low
# is the fastest that keeps the quality. FrontierCode stands for writing code,
# where opus low already matches opus high. Terminal-Bench stands for work that
# runs and measures things, where medium gains 4 points for 1.5 min. A panel
# waits for its slowest seat, so every seat stays under 18 min; fable at medium
# leads all rows on repository Q&A.
# Upstream's cross-judge never comes from the parent's vendor, so the pool stays
# idle in Claude Code, where every model is Claude.
import ./render.nix {
  source = "claude.nix";
  defaultModel = "opus low";
  featureModel = "opus low";
  bugFixModel = "opus medium";
  perfIssueModel = "opus medium";
  hillclimbModel = "opus medium";
  panel = [
    "opus medium"
    "sonnet high"
    "fable medium"
  ];
  notes = "A value is `<model> <effort>`, passed as the `Agent` call's `model` and `effort`.";
}
