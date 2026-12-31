{ pkgs, inputs }:
let
  inherit (pkgs) lib;
  pstack = import ../pstack { inherit pkgs inputs; };
  fragments = {
    codex = pstack.codex.sheet;
    pi = pstack.pi.sheet;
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
