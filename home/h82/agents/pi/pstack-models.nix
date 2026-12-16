# Per-role model choices for the pstack skills, in the shape /setup-pstack
# writes. The roles are data rather than a hand-written sheet so
# tests/pi-pstack-models.py can check every value against the Synthetic
# snapshot: a model the provider stops serving, or an effort level it no
# longer advertises, then fails a check instead of failing a dispatch.
#
# The choices follow Artificial Analysis Intelligence Index v5.0.2 data
# fetched 2026-12-07, ranked by engineering capability, Terminal-Bench 4.1,
# FrontierCode-AA, HLE-Diamond, and the personality indexes rather than by
# price tier. The session default model and effort are pi's own settings,
# not this sheet, so pi's session runs the sonnet-tier model at the effort the sonnet
# roles run at (high) via the settings.json declaration in pi.nix.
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
    opus = model "hf:zai-org/GLM-5.3";
    fable = model "hf:moonshotai/Kimi-K3.1-Pro";
    sonnet = model "hf:deepseek-ai/DeepSeek-V4.1-Flash-1017";
    haiku = model "hf:thinkingmachines/Inkling-2-Mini";
  };

  # DeepSeek is the sonnet role: its only measured high-capability variant is
  # (Max)=32 versus (High)=29, and its default effort is high, so the sonnet
  # role runs at high rather than xhigh (unmeasured) or max (unnecessary for
  # routine work). GLM-5.3 and Kimi are measured at max (32/47), Inkling at
  # xhigh (20).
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
        "haiku @xhigh"
      ];
    }
    {
      name = "arena cross-judge pool";
      models = [
        "opus"
        "fable"
        "sonnet @high"
        "haiku @xhigh"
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
        "haiku @xhigh"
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
