# Per-role model choices for the pstack skills, in the shape /setup-pstack
# writes. The roles are data rather than a hand-written sheet so
# tests/pi-pstack-models.py can check every value against the Synthetic
# snapshot: a model the provider stops serving, or an effort level it no
# longer advertises, then fails a check instead of failing a dispatch.
#
# The choices follow Artificial Analysis Intelligence Index v5.0.2 data
# fetched 2026-12-16, ranked by the index and time per task, with
# Terminal-Bench 4.1 and FrontierCode-AA 2.0 as tiebreaks. Each alias takes
# the strongest model at its tier's speed; see the ranking below. pi.nix reads
# the opus alias from here as the session default model, run at high; the
# sonnet model takes no image input, so it cannot be the session default.
#
# Agent dispatch note: pi passes a role's slug as the subagent's model, and
# the slug's full ID is read from the `pi models:` line under the heading, so a
# model that does not serve an effort the role asks for fails at validation
# rather than at a dispatch.
let
  provider = "synthetic";
  model = id: "${provider}/${id}";

  # The aliases the pstack skills speak, re-pointed at synthetic-provider
  # models: the catalog has no opus/fable/sonnet/haiku defaults, so without
  # this line each alias resolves to an Anthropic ID the session cannot use.
  piModels = {
    opus = model "hf:deepseek-ai/DeepSeek-V4.1-Flash-1214";
    fable = model "hf:moonshotai/Kimi-K3.1-Pro";
    sonnet = model "hf:Amazon-FMR/Ergo";
    haiku = model "hf:deepseek-ai/DeepSeek-V4.1-Flash-1017";
  };

  # Every model the snapshot serves, from Artificial Analysis: Intelligence
  # Index, minutes per index task, Terminal-Bench 4.1, FrontierCode-AA 2.0.
  #   Kimi K3.1 Pro (max)             47, 38.2 min, 68.2%, 25.5%  -> fable
  #   DeepSeek V4.1 Flash 1214 (max)  41, 14.7 min, 53.0%, 28.4%  -> opus
  #   Amazon Ergo                     38,  7.1 min, 49.0%, 28.8%  -> sonnet
  #   DeepSeek V4.1 Flash 1017 (max)  32, 10.3 min, 32.3%, 28.2%
  #   DeepSeek V4.1 Flash 1017 (high) 29,  7.8 min                -> haiku
  #   GLM-5.3 (max)                   32, 21.1 min, 40.9%, 21.6%
  #   GLM-5.3 (low)                   23, 10.1 min
  #   GLM-5.3-Flash (max)             28, 35.5 min, 32.8%, 17.2%
  #   Inkling 2 Mini                  20, 20.0 min
  #   Qwen3.8 27B (xhigh)             20, 28.1 min
  #   gpt-oss-120b (high)              4,  5.1 min
  #   GLM-4.7-Flash                   unmeasured
  # fable is the strongest model, so its time does not count against it.
  # opus, sonnet and haiku each take the best score at their speed: opus the
  # strongest model under 15 min, sonnet and haiku the two strongest under
  # 8 min. GLM-5.3 takes no seat: DeepSeek 1017 matches its score in half the
  # time at max, and beats its low effort on both. haiku shares DeepSeek's
  # family with opus, so the four-seat panels hold three families. Artificial
  # Analysis names no effort for Ergo, so the sonnet roles run it at high, the
  # level the old sonnet ran at.
  roles = [
    {
      name = "feature, refactoring";
      models = [ "sonnet @high" ];
    }
    {
      name = "bug-fix";
      models = [ "opus" ];
    }
    {
      name = "perf-issue";
      models = [ "opus" ];
    }
    {
      name = "hillclimb";
      models = [ "opus" ];
    }
    {
      name = "judgment and prose";
      models = [ "opus" ];
    }
    {
      name = "strongest judgment";
      models = [ "fable" ];
    }
    {
      name = "arena runners";
      models = [
        "opus"
        "fable"
        "sonnet @high"
        "haiku @high"
      ];
    }
    {
      name = "arena cross-judge pool";
      models = [
        "opus"
        "fable"
        "sonnet @high"
        "haiku @high"
      ];
    }
    {
      name = "swarm workers";
      models = [ "opus" ];
    }
    {
      name = "interrogate reviewers";
      models = [
        "opus"
        "fable"
        "sonnet @high"
        "haiku @high"
      ];
    }
    {
      name = "thermos reviewers";
      models = [ "opus" ];
    }
    {
      name = "no-comments reviewer";
      models = [ "opus" ];
    }
  ];

  line = role: "${role.name}: ${builtins.concatStringsSep ", " role.models}";

  # The alias order is the one /setup-pstack documents, so the sheet reads
  # the same way every time.
  piModelLine = builtins.concatStringsSep ", " (
    map (alias: "${alias}=${piModels.${alias}}") [
      "opus"
      "fable"
      "sonnet"
      "haiku"
    ]
  );
in
{
  inherit roles piModels;

  # The relative path Home Manager links the sheet at, relative to the home
  # directory. Pi never rewrites the sheet, so a symlink is safe here.
  path = ".pi/agent/pstack-models.md";

  text = ''
    # pstack model configuration

    Per-role model overrides for pstack skills. Each pstack SKILL.md names its defaults in a Models section; the values below override those defaults. The values are declared in the dotfiles' `home/h82/agents/pi/pstack-models.nix`; edit that file and rebuild rather than this generated sheet. A value of `inherit-parent` or `auto` runs that role on the parent session's model; an alias entry in a panel list counts toward that panel's fan-out. A role value is `<alias>`, running at the sheet's `default effort`, or `<alias> @<level>`, running at that level. `default effort` itself fills in `session` if this line is removed, which starts from the session's thinking level. `session hook: off` stops the pstack Pi extension adding the poteto-mode mandate to the system prompt; any other value, or no line, leaves it on. `pi agent host: t3` makes the extension's `agent` tool start each subagent as a T3 Code child thread through T3 Code's `delegate_task` when Pi runs inside T3 Code (T3 Code sets `T3_MCP_URL` and `T3_MCP_BEARER_TOKEN`); outside T3 Code it starts a `pi --mode rpc` child as before. The root session's default model and effort are pi's own settings, not this sheet; see the declaration in `home/h82/agents/pi.nix`.

    pi models: ${piModelLine}

    ${builtins.concatStringsSep "\n" (map line roles)}

    default effort: max
    session hook: on
    pi agent host: t3
  '';
}
