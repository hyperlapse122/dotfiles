# Per-role model choices for the pstack skills. tests/pi-pstack-models.py checks
# every value against the Synthetic snapshot: a model the provider stops
# serving, or an effort level it no longer advertises, then fails a check
# instead of failing a dispatch.
#
# The choices follow Artificial Analysis Intelligence Index v5.0.2 data
# fetched 2026-12-16, ranked by the index and time per task, with
# Terminal-Bench 4.1 and FrontierCode-AA 2.0 as tiebreaks. Each alias takes
# the strongest model at its tier's speed; see the ranking below. pi.nix reads
# the opus alias from here as the session default model, run at high; the
# sonnet model takes no image input, so it cannot be the session default.
#
# Pi's subagent tool takes no model argument, only an agent name, and reads the
# model from that agent's file. port.nix therefore writes one agent file per
# agent type and alias, such as poteto-agent-sonnet, and the sheet names aliases.
let
  provider = "synthetic";
  model = id: "${provider}/${id}";

  models = {
    opus = {
      model = model "hf:deepseek-ai/DeepSeek-V4.1-Flash-1214";
      effort = "max";
    };
    fable = {
      model = model "hf:moonshotai/Kimi-K3.1-Pro";
      effort = "max";
    };
    sonnet = {
      model = model "hf:Amazon-FMR/Ergo";
      effort = "high";
    };
    haiku = {
      model = model "hf:zai-org/GLM-5.3";
      effort = "low";
    };
  };

  # Every model the snapshot serves, from Artificial Analysis: Intelligence
  # Index, minutes per index task, Terminal-Bench 4.1, FrontierCode-AA 2.0.
  #   Kimi K3.1 Pro (max)             47, 38.2 min, 68.2%, 25.5%  -> fable
  #   DeepSeek V4.1 Flash 1214 (max)  41, 14.7 min, 53.0%, 28.4%  -> opus
  #   Amazon Ergo                     38,  7.1 min, 49.0%, 28.8%  -> sonnet
  #   GLM-5.3 (max)                   32, 21.1 min, 40.9%, 21.6%
  #   GLM-5.3 (low)                   23, 10.1 min                -> haiku
  #   GLM-5.3-Flash (max)             28, 35.5 min, 32.8%, 17.2%
  #   Inkling 2 Mini                  20, 20.0 min
  #   Qwen3.8 27B (xhigh)             20, 28.1 min
  #   gpt-oss-120b (high)              4,  5.1 min
  #   GLM-4.7-Flash                   unmeasured
  # fable is the strongest model, so its time does not count against it.
  # opus, sonnet and haiku each take the best score at their speed: opus the
  # strongest model under 15 min, sonnet the strongest under 8 min, and haiku
  # the strongest of the rest under 15 min. Synthetic stopped serving DeepSeek
  # V4.1 Flash 1017, the old haiku, on 2026-12-18; the only other model under
  # 8 min is gpt-oss-120b, scoring 4, so haiku moves to GLM-5.3 at low. haiku is
  # now a fourth family, so the four-seat panels hold four families. Artificial
  # Analysis names no effort for Ergo, so the sonnet roles run it at high, the
  # level the old sonnet ran at.
in
{
  inherit models;
  sheet = import ./render.nix {
    source = "pi.nix";
    defaultModel = "opus";
    featureModel = "sonnet";
    panel = [
      "opus"
      "fable"
      "sonnet"
      "haiku"
    ];
    notes = "A value is an alias with a fixed model and effort. Append it to the agent type to pick the `subagent` tool's `agent`, as in `poteto-agent-sonnet`.";
  };
}
