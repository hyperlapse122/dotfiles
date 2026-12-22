# Role choices follow the Artificial Analysis Coding Agent Index v2.1, measured
# in Claude Code and fetched 2026-12-22: index, FrontierCode-AA 2.0, minutes and
# API cost per task. The aliases resolved to Opus 5.6, Sonnet 5.6, Fable 5.2.
#   opus low       57.5  53.9  13.4 min  $1.56  -> swarm
#   opus medium    57.6  53.0  14.9 min  $1.64  -> defaultModel in a medium session
#   opus high      58.7  53.7  18.2 min  $2.06  -> bug-fix, perf-issue
#   opus xhigh     59.7  54.5  24.3 min  $3.11  -> thermos, panel
#   opus max       59.8  53.2  65.2 min  $10.92 -> strongest judgment
#   sonnet medium  50.2  42.8  15.4 min  $0.66
#   sonnet high    53.6  51.1  17.6 min  $1.00  -> feature, refactoring
#   sonnet xhigh   57.2  51.2  24.1 min  $1.68  -> panel
#   fable high     58.2  48.7  31.3 min  $7.51  -> panel
#   haiku max      29.6  23.1  77.4 min  $2.25
# Strongest judgment follows the general Intelligence Index instead, where opus
# max leads fable max, 64.8 to 61.6. The cross-judge is the first panel entry from
# outside the parent's family, so sonnet comes before the slower fable.
import ./render.nix {
  path = ".claude/pstack-models.md";
  defaultModel = "opus";
  featureModel = "sonnet @high";
  bugFixModel = "opus @high";
  perfIssueModel = "opus @high";
  strongestModel = "opus @max";
  swarmModel = "opus @low";
  thermosModel = "opus @xhigh";
  panel = [
    "opus @xhigh"
    "sonnet @xhigh"
    "fable @high"
  ];
  prefix = ''
    Per-role model overrides for pstack skills. Each pstack SKILL.md names its defaults in a Models section; the values here override those defaults. The values are declared in the dotfiles' `home/h82/agents/pstack/claude.nix`; edit that file and rebuild rather than this linked copy. Delete a line to fall back to the skill default. A value of `inherit-parent` or `auto` runs that role on the parent session's model (the `Agent` call omits `model`); an alias entry in a panel list still counts toward that panel's fan-out. A model may carry a reasoning effort, as in `opus @xhigh` (levels: low, medium, high, xhigh, max); the role's subagent then runs at that level, each entry of a panel list on its own. `default effort` sets the level for a value without one; `session` uses the runtime's platform mapping to start from the parent session's effort. On Codex this requires active-turn metadata or an explicit effort choice. `session hook: off` stops the supported runtime's pstack routing hook from injecting the poteto-mode mandate; any other value, or no line, leaves it on. Setting `PSTACK_SESSION_HOOK=off` in the environment also keeps the hook off on Claude Code, and on Codex, GitHub Copilot, Muse, Antigravity, and Vibe when the runtime passes the variable to its hooks; MiniMax Code passes its hooks a fixed set of variables, and the Pi, OMP, and OpenCode 2 plugins read only the sheet.

  '';
}
