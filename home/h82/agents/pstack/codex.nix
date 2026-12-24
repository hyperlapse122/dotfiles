let
  astraMedium = "gpt-6.3-astra @medium";
  solMedium = "gpt-6.2-sol @medium";
in
import ./render.nix {
  path = ".codex/pstack-models.md";
  defaultModel = "gpt-6.3-astra @low";
  defaultEffort = "low";
  featureModel = solMedium;
  bugFixModel = astraMedium;
  perfIssueModel = astraMedium;
  hillclimbModel = astraMedium;
  strongestModel = "gpt-6.3-astra @high";
  thermosModel = solMedium;
  panel = [
    astraMedium
    solMedium
    "gpt-6.1-terra @medium"
    "gpt-6-luna @medium"
  ];
}
