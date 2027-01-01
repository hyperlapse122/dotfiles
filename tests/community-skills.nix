/*
  Check interface:

    import ./tests/community-skills.nix { inherit pkgs; }

  Asserts that the community skill registry installs the skills the owner
  admits, and nothing else.

  Verifies:
  - a fixture entry with no declared license becomes a skill directory holding
    SKILL.md and a LICENSE-SOURCE note that carries the owner's text and names
    the source commit.
  - a fixture entry that names a license file gets that file beside SKILL.md,
    and a launcher that is executable at the source stays executable.
  - evaluated through the real skills module, each fixture skill is linked into
    the Claude Code, pi, and Codex skill roots as a directory with SKILL.md,
    the license file and its text.
  - evaluation fails for two entries with one name, for a name another skill
    already uses, for a name a skill domain already uses, for a name or path
    that could leave the skill root, for an unpinned or malformed commit or
    hash, and for an entry that names both or neither of a license file and a
    license note.
  - the shipped registry lists the admitted skills, links each into every skill
    root except claude-api into Claude Code's, which bundles its own, and the
    agents module list imports the registry module.

  Evaluation failures are forced with deepSeq, because tryEval only catches a
  throw that is actually evaluated.

  The builder collects every failure instead of exiting at the first.
*/
{ pkgs }:
let
  inherit (pkgs) lib;

  agents = ../home/h82/agents;
  esc = value: lib.escapeShellArg (toString value);

  roots = [
    ".claude/skills"
    ".pi/agent/skills"
    ".agents/skills"
  ];

  fixtureTree = pkgs.runCommand "community-skill-fixture" { } ''
    mkdir -p $out/skills/demo-skill $out/skills/licensed-skill
    printf -- '---\nname: demo-skill\ndescription: A fixture skill.\n---\n# Demo\n' > $out/skills/demo-skill/SKILL.md
    printf -- '---\nname: licensed-skill\ndescription: A fixture skill.\n---\n# Licensed\n' > $out/skills/licensed-skill/SKILL.md
    printf '#!/bin/sh\n' > $out/skills/licensed-skill/launcher
    chmod +x $out/skills/licensed-skill/launcher
    printf 'FIXTURE LICENSE TEXT\n' > $out/LICENSE
  '';

  build = import (agents + "/community-skills-lib.nix") {
    inherit lib pkgs;
    fetch = _entry: fixtureTree;
  };

  commit = "0123456789abcdef0123456789abcdef01234567";
  hash = "sha256-${lib.concatStrings (lib.replicate 43 "A")}=";
  base = {
    owner = "example";
    repo = "skills";
    rev = commit;
    inherit hash;
  };

  unlicensed = base // {
    name = "demo-skill";
    path = "skills/demo-skill";
    licenseNote = "No license declared at source";
  };
  licensed = base // {
    name = "licensed-skill";
    path = "skills/licensed-skill";
    license = "LICENSE";
  };

  # The real skills module, with the one option Home Manager declares that it
  # writes to stubbed, so each fixture skill's links can be materialized.
  evaluate =
    modules:
    lib.evalModules {
      specialArgs = { inherit pkgs lib; };
      modules = [
        (agents + "/skills.nix")
        {
          options.home.file = lib.mkOption {
            type = lib.types.attrsOf lib.types.anything;
            default = { };
          };
        }
      ]
      ++ modules;
    };

  withRegistry = entries: { my.agentSkills = build entries; };
  installed = evaluate [
    (withRegistry [
      unlicensed
      licensed
    ])
  ];

  # True when forcing every skill the configuration declares throws.
  fails =
    modules:
    let
      result = builtins.tryEval (
        builtins.deepSeq (map toString (lib.attrValues (evaluate modules).config.my.agentSkills)) true
      );
    in
    !result.success;

  failsToBuild =
    entries:
    !(builtins.tryEval (builtins.deepSeq (map toString (lib.attrValues (build entries))) true)).success;

  placeholder = pkgs.runCommand "existing-skill" { } "mkdir $out";

  rejected = [
    {
      label = "two entries with one name";
      fails = failsToBuild [
        unlicensed
        unlicensed
      ];
    }
    {
      label = "a name another skill already uses";
      fails = fails [
        (withRegistry [ unlicensed ])
        { my.agentSkills.demo-skill = placeholder; }
      ];
    }
    {
      label = "a name a skill domain already uses";
      fails = fails [
        (withRegistry [ (unlicensed // { name = "web-lenses"; }) ])
        { my.agentSkillReferences.web-lenses = { }; }
      ];
    }
    {
      label = "a name that climbs out of the skill root";
      fails = failsToBuild [ (unlicensed // { name = "../escape"; }) ];
    }
    {
      label = "a name with a separator";
      fails = failsToBuild [ (unlicensed // { name = "a/b"; }) ];
    }
    {
      label = "a path that climbs out of the source";
      fails = failsToBuild [ (unlicensed // { path = "../outside"; }) ];
    }
    {
      label = "an absolute path";
      fails = failsToBuild [ (unlicensed // { path = "/etc"; }) ];
    }
    {
      label = "a branch name in place of a commit";
      fails = failsToBuild [ (unlicensed // { rev = "main"; }) ];
    }
    {
      label = "a hash that is not an SRI sha256";
      fails = failsToBuild [ (unlicensed // { hash = "abc"; }) ];
    }
    {
      label = "both a license file and a license note";
      fails = failsToBuild [ (unlicensed // { license = "LICENSE"; }) ];
    }
    {
      label = "neither a license file nor a license note";
      fails = failsToBuild [ (removeAttrs unlicensed [ "licenseNote" ]) ];
    }
  ];

  shipped = builtins.fromJSON (builtins.readFile (agents + "/community-skills.json"));
  shippedConfig = (evaluate [ (agents + "/community-skills.nix") ]).config;
  defaultImports = builtins.readFile (agents + "/default.nix");

  links = lib.concatStringsSep "\n" (
    lib.mapAttrsToList (target: file: ''
      mkdir -p "$home/$(dirname ${esc target})"
      ln -s ${file.source} "$home/"${esc target}
    '') installed.config.home.file
  );

  names = [
    "demo-skill"
    "licensed-skill"
  ];

  shippedNames = lib.sort lib.lessThan (map (entry: entry.name) shipped.skills);
  elevenLabsNames = [
    "agents"
    "dubbing"
    "migration"
    "music"
    "onboarding"
    "realtime"
    "setup-api-key"
    "sound-effects"
    "speech-engine"
    "speech-to-text"
    "text-to-speech"
    "voice-changer"
    "voice-isolator"
  ];
  elevenLabsSource = pkgs.fetchFromGitHub {
    owner = "elevenlabs";
    repo = "skills";
    rev = "0b96c4747da23706eb3dcd1a305f3424417d3c10";
    hash = "sha256-C4yS04CA7SYA2yAXCArhJ4vDHU62W8OTv/enU7/ZDas=";
  };
  lynxNames = [
    "agent-lynx"
    "habitat-usage"
    "lynx-a2ui"
    "lynx-api-docs"
    "lynx-check-css-support"
    "lynx-debug-info-remapping"
    "lynx-devtool"
    "lynx-openui"
    "lynx-recorder"
    "lynx-recorder-fixture"
    "lynx-simulator"
    "lynx-tasm-codec"
    "lynx-trace-analysis"
    "lynx-trace-record"
    "lynx-typescript"
    "lynx-ui"
    "reactlynx-best-practices"
    "rspeedy-bundle-size"
    "vanilla-lynx"
  ];
  lynxSource = pkgs.fetchFromGitHub {
    owner = "lynx-community";
    repo = "skills";
    rev = "4363b6cc3e43fd089087efd40fc61b1345374f84";
    hash = "sha256-+sCHWHGO4b17oPK2s1jkJoji4WciqYGNB2RYvPgjslY=";
  };
  claudeApiSource = pkgs.fetchFromGitHub {
    owner = "anthropics";
    repo = "skills";
    rev = "719bc4d770751e89b8937629f83a2f87bcdef070";
    hash = "sha256-xpSuQcB2C81rJ4PZmTVooP7ZImtxVAbYtRzOsiNC2/I=";
  };
  agentReadinessSource = pkgs.fetchFromGitHub {
    owner = "cursor";
    repo = "cookbook";
    rev = "0483bbf9cc7e31393042acfd0604efcae30f3709";
    hash = "sha256-fpixamkGIea8naPQ+MEPcI8poJjKCyjEW8GD7oAIML4=";
  };
  designNames = [
    "apple-design"
    "balise-ux-writing"
    "better-accessibility"
    "better-colors"
    "better-interface"
    "better-layout"
    "better-motion"
    "better-typography"
    "better-ui"
    "better-writing"
    "dxe-intentional-craft"
    "dxe-semantic-html-first"
    "emilkowalski-motion"
    "interface-review"
    "minimalist-ui"
    "screen-reader-testing"
  ];
  expectedShippedNames = lib.sort lib.lessThan (
    elevenLabsNames
    ++ lynxNames
    ++ designNames
    ++ [
      "agent-readiness"
      "claude-api"
      "gpui-kit"
      "gpui-kit-design-guides"
    ]
  );
  shippedSkillNames = lib.sort lib.lessThan (builtins.attrNames shippedConfig.my.agentSkills);
  shippedLinks = lib.sort lib.lessThan (builtins.attrNames shippedConfig.home.file);
  expectedShippedLinks = lib.sort lib.lessThan (
    lib.remove ".claude/skills/claude-api" (
      lib.concatMap (root: map (name: "${root}/${name}") expectedShippedNames) roots
    )
  );
in
pkgs.runCommand "community-skills-tests" { } ''
  failed=0

  skill=${(build [ unlicensed ])."demo-skill"}
  if [ ! -f "$skill/SKILL.md" ]; then
    echo 'the unlicensed fixture skill has no SKILL.md' >&2
    failed=1
  fi
  if ! grep -qF 'No license declared at source' "$skill/LICENSE-SOURCE"; then
    echo 'LICENSE-SOURCE does not carry the owner license note' >&2
    failed=1
  fi
  if ! grep -qF ${esc commit} "$skill/LICENSE-SOURCE"; then
    echo 'LICENSE-SOURCE does not name the source commit' >&2
    failed=1
  fi

  skill=${(build [ licensed ])."licensed-skill"}
  if ! cmp -s "$skill/LICENSE" ${fixtureTree}/LICENSE; then
    echo 'the licensed fixture skill lacks the source license file' >&2
    failed=1
  fi
  if [ ! -x "$skill/launcher" ]; then
    echo 'the licensed fixture skill lost the executable bit of its launcher' >&2
    failed=1
  fi
  if [ -e "$skill/LICENSE-SOURCE" ]; then
    echo 'a skill with a license file must not carry a LICENSE-SOURCE note' >&2
    failed=1
  fi

  home=$TMPDIR/home
  mkdir -p "$home"
  ${links}
  for root in ${lib.escapeShellArgs roots}; do
    for name in ${lib.escapeShellArgs names}; do
      if [ ! -f "$home/$root/$name/SKILL.md" ]; then
        echo "missing $root/$name/SKILL.md" >&2
        failed=1
      fi
    done
    if [ ! -f "$home/$root/demo-skill/LICENSE-SOURCE" ] || [ ! -f "$home/$root/licensed-skill/LICENSE" ]; then
      echo "the license files are not linked into $root" >&2
      failed=1
    fi
  done
  if [ "$(find "$home" -type l | wc -l)" != ${
    toString (builtins.length roots * builtins.length names)
  } ]; then
    echo 'a skill root holds something other than the fixture skills' >&2
    failed=1
  fi

  ${lib.concatMapStringsSep "\n" (
    case:
    lib.optionalString (!case.fails) ''
      echo ${esc "evaluation accepted ${case.label}"} >&2
      failed=1
    ''
  ) rejected}

  ${lib.optionalString (shippedNames != expectedShippedNames) ''
    echo 'the shipped registry must list exactly ${lib.concatStringsSep ", " expectedShippedNames}, got:' "${lib.concatStringsSep " " shippedNames}" >&2
    failed=1
  ''}
  ${lib.optionalString (shippedSkillNames != expectedShippedNames) ''
    echo 'the shipped registry must install exactly ${lib.concatStringsSep ", " expectedShippedNames}, got:' "${lib.concatStringsSep " " shippedSkillNames}" >&2
    failed=1
  ''}
  ${lib.optionalString (shippedLinks != expectedShippedLinks) ''
    echo 'the shipped registry must link ${lib.concatStringsSep ", " expectedShippedLinks}, got:' "${lib.concatStringsSep " " shippedLinks}" >&2
    failed=1
  ''}
  ${lib.concatMapStringsSep "\n" (name: ''
    skill=${shippedConfig.my.agentSkills.${name}}
    grep -qx 'name: ${name}' "$skill/SKILL.md" || failed=1
    diff -r --exclude=LICENSE ${elevenLabsSource}/${name} "$skill" || failed=1
    cmp "$skill/LICENSE" ${elevenLabsSource}/LICENSE || failed=1
  '') elevenLabsNames}
  ${lib.concatMapStringsSep "\n" (name: ''
    skill=${shippedConfig.my.agentSkills.${name}}
    upstream=${lynxSource}/skills/${name}
    license=${lynxSource}/LICENSE
    if [ -f "$upstream/LICENSE" ]; then
      license="$upstream/LICENSE"
    fi
    grep -Fxq 'name: ${name}' "$skill/SKILL.md" || failed=1
    diff -r --exclude=LICENSE "$upstream" "$skill" || failed=1
    cmp "$skill/LICENSE" "$license" || failed=1
  '') lynxNames}
  ${lib.concatMapStringsSep "\n" (name: ''
    skill=${shippedConfig.my.agentSkills.${name}}
    grep -Fxq 'name: ${name}' "$skill/SKILL.md" || failed=1
    test -s "$skill/LICENSE" || failed=1
    if find "$skill" ! -type d ! -name '*.md' ! -name '*.yaml' ! -name LICENSE -print -quit | grep -q .; then
      echo "unexpected file in $skill" >&2
      failed=1
    fi
  '') designNames}
  skill=${shippedConfig.my.agentSkills.agent-readiness}
  upstream=${agentReadinessSource}/software-factory/agent-readiness/plugin
  diff -r --exclude=LICENSE "$upstream/skills/agent-readiness" "$skill" || failed=1
  cmp "$skill/LICENSE" "$upstream/LICENSE" || failed=1
  # The launcher checks the Node.js version itself before it prints its usage.
  if [ ! -x "$skill/scripts/readiness" ] \
    || ! PATH=${
      lib.makeBinPath [ pkgs.nodejs ]
    }:$PATH sh "$skill/scripts/readiness" --help | grep '^readiness <command>' >/dev/null; then
    echo 'the agent-readiness launcher must be executable and run on the packaged Node.js' >&2
    failed=1
  fi
  diff -r ${claudeApiSource}/skills/claude-api ${shippedConfig.my.agentSkills.claude-api} || failed=1
  ${lib.optionalString (!lib.hasInfix "./community-skills.nix" defaultImports) ''
    echo 'home/h82/agents/default.nix must import the community skill registry module' >&2
    failed=1
  ''}

  if [ "$failed" != "0" ]; then
    exit 1
  fi
  touch $out
''
