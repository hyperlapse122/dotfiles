{ pkgs }:
let
  slots = [
    "orchestration"
    "end"
  ];
  fragments = {
    claude.orchestration = builtins.readFile ./claude.md.tmpl;
    codex.end = "{{- if .codex }}\n\n${(import ../pstack/codex.nix).models}{{- end }}\n";
    pi = { };
  };
  renderSlot =
    slot: pkgs.lib.concatMapStrings (fragment: fragment.${slot} or "") (builtins.attrValues fragments);
in
pkgs.writeText "instructions.md.tmpl" (
  builtins.replaceStrings (map (slot: "{{/* ${slot} */}}\n") slots) (map renderSlot slots) (
    builtins.readFile ./instructions.md.tmpl
  )
)
