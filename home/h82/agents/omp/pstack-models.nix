# Per-role model choices for the pstack skills, in the shape /setup-pstack
# writes. The roles are data rather than a hand-written sheet so tests/omp.nix
# can check every value against the per-call allow-list in
# ~/.omp/agent/config.yml: a model the allow-list drops then fails a check
# instead of failing a dispatch.
#
# omp passes a task call's `model` exactly as written, so each value carries its
# reasoning effort as a `:level` suffix. task.perCallModelAllow bounds which
# selectors a subagent may request.
#
# Artificial Analysis Intelligence Index v5.0.2 (read 2026-12-07), index /
# FrontierCode-AA 2.0 / Terminal-Bench 4.1 / time per task:
#   Kimi K3.1 Pro max         46.6 / 25.5 / 68.2 / 37.5 min
#   DeepSeek V4.1 Flash max   32.4 / 28.2 / 32.3 / 11.5 min
#   GLM-5.3 max               31.6 / 21.6 / 40.9 / 23.9 min
#   GLM-5.3-Flash max         27.7 / 17.2 / 32.8 / 38.9 min
#   Qwen3.8-27B xhigh         20.1 / 14.9 /  5.6 / 28.5 min
#   Inkling 2 Mini            20.1 / 15.1 /  5.6 / 14.3 min
#   gpt-oss-120b high          3.8 /  0.0 /  0.0 /  5.8 min
# A role takes the metric its work turns on. Code-changing work follows
# FrontierCode, debugging follows Terminal-Bench, and review and judgment follow
# the overall index. DeepSeek keeps the code, iteration, and bulk seats for its
# speed; Kimi takes the deep-reasoning and review seats.
let
  provider = "synthetic";
  model = id: level: "${provider}/${id}:${level}";

  roles = [
    {
      name = "feature, refactoring";
      models = [ (model "hf:deepseek-ai/DeepSeek-V4.1-Flash-1017" "max") ];
    }
    {
      name = "bug-fix";
      models = [ (model "hf:moonshotai/Kimi-K3.1-Pro" "max") ];
    }
    {
      name = "perf-issue";
      models = [ (model "hf:moonshotai/Kimi-K3.1-Pro" "max") ];
    }
    {
      name = "hillclimb";
      models = [ (model "hf:deepseek-ai/DeepSeek-V4.1-Flash-1017" "max") ];
    }
    {
      name = "judgment and prose";
      models = [ (model "hf:moonshotai/Kimi-K3.1-Pro" "max") ];
    }
    {
      name = "strongest judgment";
      models = [ (model "hf:moonshotai/Kimi-K3.1-Pro" "max") ];
    }
    {
      name = "arena runners";
      models = [
        (model "hf:moonshotai/Kimi-K3.1-Pro" "max")
        (model "hf:deepseek-ai/DeepSeek-V4.1-Flash-1017" "max")
        (model "hf:zai-org/GLM-5.3" "max")
        (model "hf:Qwen/Qwen3.8-27B" "xhigh")
      ];
    }
    {
      name = "arena cross-judge pool";
      models = [
        (model "hf:moonshotai/Kimi-K3.1-Pro" "max")
        (model "hf:zai-org/GLM-5.3" "max")
        (model "hf:deepseek-ai/DeepSeek-V4.1-Flash-1017" "max")
        (model "hf:Qwen/Qwen3.8-27B" "xhigh")
      ];
    }
    {
      name = "swarm workers";
      models = [ (model "hf:deepseek-ai/DeepSeek-V4.1-Flash-1017" "high") ];
    }
    {
      name = "interrogate reviewers";
      models = [
        (model "hf:moonshotai/Kimi-K3.1-Pro" "max")
        (model "hf:zai-org/GLM-5.3" "max")
        (model "hf:deepseek-ai/DeepSeek-V4.1-Flash-1017" "max")
        (model "hf:Qwen/Qwen3.8-27B" "xhigh")
      ];
    }
    {
      name = "thermos reviewers";
      models = [ (model "hf:moonshotai/Kimi-K3.1-Pro" "max") ];
    }
    {
      name = "no-comments reviewer";
      models = [ (model "hf:moonshotai/Kimi-K3.1-Pro" "max") ];
    }
  ];

  line = role: "${role.name}: ${builtins.concatStringsSep ", " role.models}";
in
{
  inherit roles;

  # The relative path Home Manager links the sheet at, and the path the omp
  # plugin reads. The module and the check read it here so the link and the
  # plugin cannot disagree.
  path = ".omp/pstack-models.md";

  text = ''
    # pstack model configuration

    Per-role model choices for pstack skills on omp. omp passes each value as a
    task call's exact model selector, so the reasoning effort rides the selector
    as a `:level` suffix. The values are declared in the dotfiles'
    `home/h82/agents/omp/pstack-models.nix`; edit that file and rebuild rather
    than this generated sheet. `task.perCallModelAllow` in
    `~/.omp/agent/config.yml` bounds which selectors a subagent may request.
    The `session hook` line keeps the pstack routing mandate on.

    ${builtins.concatStringsSep "\n" (map line roles)}

    session hook: on
  '';
}
