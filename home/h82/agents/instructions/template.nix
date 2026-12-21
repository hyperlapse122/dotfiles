{ pkgs }:
let
  codex = import ../pstack/codex.nix;
in
pkgs.writeText "instructions.md.tmpl" ''
  ${builtins.readFile ./instructions.md.tmpl}{{- if .codex }}

  ${codex.models}{{- end }}
''
