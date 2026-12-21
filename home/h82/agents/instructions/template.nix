{ pkgs }:
let
  inherit (pkgs) lib;
  fragments = {
    claude.orchestration = builtins.readFile ./fragments/claude.md;
    codex.end = (import ../pstack).codex.sheet.models;
    pi = { };
  };
  slots = [
    "orchestration"
    "end"
  ];
  renderSlot =
    slot:
    lib.concatMapAttrsStringSep "" (
      harness: content:
      lib.optionalString (content ? ${slot}) ''
        {{- if .${harness} }}

        ${content.${slot}}{{- end }}
      ''
    ) fragments;
in
pkgs.writeText "instructions.md.tmpl" (
  builtins.replaceStrings (map (slot: "{{/* ${slot} */}}\n") slots) (map renderSlot slots) (
    builtins.readFile ./instructions.md.tmpl
  )
)
