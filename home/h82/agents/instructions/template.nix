{ pkgs }:
let
  inherit (pkgs) lib;
  pstack = import ../pstack;
  fragments = {
    claude = "@~/${pstack.claude.sheet.path}\n";
    codex = pstack.codex.sheet.models;
  };
  renderedFragments = lib.concatMapAttrsStringSep "" (harness: content: ''
    {{- if .${harness} }}

    ${content}{{- end }}
  '') fragments;
in
pkgs.writeText "instructions.md.tmpl" (
  builtins.replaceStrings [ "{{/* end */}}\n" ] [ renderedFragments ] (
    builtins.readFile ./instructions.md.tmpl
  )
)
