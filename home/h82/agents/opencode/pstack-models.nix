# Per-role model choices for the pstack skills, in the shape /setup-pstack
# writes. The roles are data rather than a hand-written sheet so tests/opencode.nix
# can check every value against the OpenCode Go snapshot: a model the provider
# stops serving, or an effort level it no longer advertises, then fails a check
# instead of failing a dispatch.
#
# The choices follow Artificial Analysis Intelligence Index v5.0.2 data fetched
# 2026-12-07, ranked by engineering capability, Terminal-Bench 4.1,
# FrontierCode-AA, HLE-Diamond, and the personality indexes rather than by
# price tier. A variant is the effort level Artificial Analysis measured for
# that model; OpenCode's subagent tool has no separate effort field, so the
# level belongs in the model ID as providerID/modelID#variant.
let
  provider = "opencode-go";
  model = id: "${provider}/${id}";

  roles = [
    {
      name = "feature, refactoring";
      models = [ "minimax-m4#max" ];
    }
    {
      name = "bug-fix";
      models = [ "kimi-k3.1-pro#max" ];
    }
    {
      name = "perf-issue";
      models = [ "kimi-k3.1-pro#max" ];
    }
    {
      name = "hillclimb";
      models = [ "step-5" ];
    }
    {
      name = "judgment and prose";
      models = [ "minimax-m4#max" ];
    }
    {
      name = "strongest judgment";
      models = [ "gemini-4-argon#high" ];
    }
    {
      name = "arena runners";
      models = [
        "minimax-m4#max"
        "kimi-k3.1-pro#max"
        "gemini-4-argon#high"
        "qwen4-max#xhigh"
      ];
    }
    {
      name = "arena cross-judge pool";
      models = [
        "minimax-m4#max"
        "gemini-4-argon#high"
        "step-5"
        "grok-4.7#xhigh"
        "claude-haiku-5-5#max"
      ];
    }
    {
      name = "swarm workers";
      models = [ "claude-haiku-5-5#max" ];
    }
    {
      name = "interrogate reviewers";
      models = [
        "minimax-m4#max"
        "gemini-4-argon#high"
        "kimi-k3.1-pro#max"
        "claude-haiku-5-5#max"
      ];
    }
    {
      name = "thermos reviewers";
      models = [ "minimax-m4#max" ];
    }
    {
      name = "no-comments reviewer";
      models = [ "minimax-m4#max" ];
    }
  ];

  line = role: "${role.name}: ${builtins.concatStringsSep ", " (map model role.models)}";
in
{
  inherit roles;

  # The relative path Home Manager links the sheet at, and the path the
  # instructions array names. Both the module and the check read it here so the
  # link and the instruction can never disagree.
  path = ".config/opencode/pstack-models.md";

  text = ''
    # pstack model configuration

    Per-role model overrides for pstack skills. Each pstack SKILL.md names its defaults in a Models section, and the values below override those defaults. The values are declared in the dotfiles' `home/h82/agents/opencode/pstack-models.nix`; edit that file and rebuild rather than this generated sheet. A value is an OpenCode model reference in `providerID/modelID#variant` form. The variant is the effort level the provider advertises, chosen from the level Artificial Analysis measured for that model. OpenCode's subagent tool has no separate effort field. The `session hook` line keeps the plugin's poteto-mode mandate in root sessions.

    ${builtins.concatStringsSep "\n" (map line roles)}

    session hook: on
  '';
}
