let
  astraMedium = "gpt-6.3-astra medium";
  solMedium = "gpt-6.2-sol medium";
in
import ./render.nix {
  source = "codex.nix";
  defaultModel = "gpt-6.3-astra low";
  featureModel = solMedium;
  bugFixModel = astraMedium;
  perfIssueModel = astraMedium;
  hillclimbModel = astraMedium;
  panel = [
    astraMedium
    solMedium
    "gpt-6.1-terra medium"
    "gpt-6-luna medium"
  ];
  notes = "A value is `<model> <effort>`, passed as `spawn_agent`'s `model` and `reasoning_effort`.";
}
