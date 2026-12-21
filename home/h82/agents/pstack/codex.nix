import ./render.nix {
  path = ".codex/pstack-models.md";
  defaultModel = "gpt-6.3-astra";
  featureModel = "gpt-6.2-sol";
  swarmModel = "gpt-6.2-sol";
  panel = [
    "gpt-6.3-astra"
    "gpt-6.2-sol"
    "gpt-6.1-terra"
    "gpt-6-luna"
  ];
}
