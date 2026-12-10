# Checks the pinned reference trees, licenses, domain entries, and their materialization in the three harness roots.
{
  pkgs,
  self,
}:
let
  inherit (pkgs) lib;

  esc = value: lib.escapeShellArg (toString value);
  sorted = lib.sort lib.lessThan;

  publishedNames = [
    "modern-web-guidance"
    "find-docs"
    "frontend-design"
    "web-design-guidelines"
    "vercel-react-best-practices"
    "vercel-composition-patterns"
    "playwright-best-practices"
    "ux-writing"
    "cli-design"
    "untangle-codebase"
    "prune-tests"
  ];

  mobileNames = [
    "vercel-react-native-skills"
    "expo-native-ui"
    "expo-upgrade"
    "expo-ui"
    "expo-animation"
    "expo-router"
    "expo-data-fetching"
  ];

  # design-lenses references written in this repository rather than taken from impeccable.
  inTreeLensReferences = [
    "ai-interaction.md"
    "ux-flows.md"
  ];

  lensReferences = [
    "adapt.md"
    "adapt.native.md"
    "android.md"
    "animate.md"
    "audit.md"
    "audit.native.md"
    "bolder.md"
    "clarify.md"
    "colorize.md"
    "craft-floor.md"
    "delight.md"
    "distill.md"
    "harden.md"
    "ios.md"
    "layout.md"
    "mode-operate.md"
    "mode-persuade.md"
    "mode-read.md"
    "onboard.md"
    "operate.md"
    "optimize.md"
    "polish.md"
    "quieter.md"
    "typeset.md"
  ];

  linkAliases = {
    vercel-react-best-practices = [
      {
        path = "async-defer-await.md";
        target = "rules/async-defer-await.md";
      }
      {
        path = "async-cheap-condition-before-await.md";
        target = "rules/async-cheap-condition-before-await.md";
      }
      {
        path = "server-hoist-static-io.md";
        target = "rules/server-hoist-static-io.md";
      }
    ];
    playwright-best-practices = [
      {
        path = "advanced/error-testing.md";
        target = "../debugging/error-testing.md";
      }
      {
        path = "advanced/service-workers.md";
        target = "../browser-apis/service-workers.md";
      }
      {
        path = "browser-apis/error-testing.md";
        target = "../debugging/error-testing.md";
      }
      {
        path = "debugging/service-workers.md";
        target = "../browser-apis/service-workers.md";
      }
      {
        path = "debugging/assertions-waiting.md";
        target = "../core/assertions-waiting.md";
      }
      {
        path = "infrastructure-ci-cd/fixtures-hooks.md";
        target = "../core/fixtures-hooks.md";
      }
    ];
  };

  # ux-writing's build-skill.sh packages only these entries from the repository root.
  selectedFiles = {
    ux-writing = [
      "SKILL.md"
      "docs"
      "examples"
      "references"
      "templates"
    ];
  };

  groups = {
    web-lenses = [
      "modern-web-guidance"
      "frontend-design"
      "web-design-guidelines"
      "vercel-react-best-practices"
      "vercel-composition-patterns"
      "playwright-best-practices"
    ];
    engineering-lenses = [
      "find-docs"
      "cli-design"
      "untangle-codebase"
      "prune-tests"
    ];
    writing-lenses = [ "ux-writing" ];
  };
  allNames = builtins.attrNames groups ++ [
    "design-lenses"
    "mobile-lenses"
  ];

  roots = [
    ".claude/skills"
    ".config/opencode/skills"
    ".pi/agent/skills"
  ];

  registry = import ../home/h82/agents/pinned-skills-pin.nix;
  upstreams = registry.upstreams or [ ];
  impeccable = registry.impeccable or { };
  pinned = upstreams ++ lib.optional (impeccable != { }) impeccable;

  lock = builtins.fromJSON (builtins.readFile ../flake.lock);

  configurations = import ./lib/configurations.nix { inherit pkgs self; };

  # The registry entry and upstream of each published skill, by name.
  registered = lib.listToAttrs (
    lib.concatMap (
      upstream:
      map (skill: lib.nameValuePair (skill.name or "") { inherit upstream skill; }) (
        upstream.skills or [ ]
      )
    ) upstreams
  );

  inputOf = name: self.inputs.${name} or null;

  homeFile =
    label: userConfig: target:
    let
      entries = lib.filter (file: (file.target or "") == target) (
        lib.attrValues (userConfig.home.file or { })
      );
      entry = if lib.length entries == 1 then lib.head entries else null;
    in
    lib.optionalString (lib.length entries != 1) ''
      echo ${esc "expected 1 home.file for ~/${target} on ${label}, found ${toString (lib.length entries)}"} >&2
      failed=1
    ''
    + lib.optionalString (entry != null) ''
      if [ ${esc (lib.boolToString (entry.enable or false))} != "true" ]; then
        echo ${esc "home.file for ~/${target} on ${label} is not enabled"} >&2
        failed=1
      fi
    '';

  # entries <dir> <expected...>: the directory's top-level entries are exactly
  # the expected names.
  entriesCheck = what: dir: expected: ''
    actual=$(ls -A ${dir} 2>/dev/null | sort | tr '\n' ' ')
    if [ "$actual" != ${esc (lib.concatMapStrings (name: "${name} ") (sorted expected))} ]; then
      echo ${esc "${what} must hold exactly ${lib.concatStringsSep ", " (sorted expected)}, got:"} "$actual" >&2
      failed=1
    fi
  '';

  frontmatter = target: label: name: ''
    if [ -L "$dir/SKILL.md" ]; then
      echo ${esc "the SKILL.md of ~/${target} on ${label} is a symlink in home-files; link the skill directory, not its files"} >&2
      failed=1
    fi
    if [ ! -f "$dir/SKILL.md" ]; then
      echo ${esc "~/${target} on ${label} holds no SKILL.md in home-files"} >&2
      failed=1
    else
      actual=$(awk '
        NR == 1 && $0 != "---" { exit }
        NR > 1 && $0 == "---" { exit }
        NR > 1 && /^name:/ { sub(/^name:[ ]*/, ""); print; exit }
      ' "$dir/SKILL.md")
      if [ "$actual" != ${esc name} ]; then
        echo ${esc "the SKILL.md of ~/${target} on ${label} must declare name ${name}, got:"} "'$actual'" >&2
        failed=1
      fi
      description=$(awk '
        NR == 1 && $0 != "---" { exit }
        NR > 1 && $0 == "---" { exit }
        NR > 1 && /^description:/ { sub(/^description:[ ]*/, ""); print; exit }
      ' "$dir/SKILL.md")
      description=$(printf '%s' "$description" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//; s/^"(.*)"$/\1/; s/^'"'"'(.*)'"'"'$/\1/; s/^[[:space:]]+//; s/[[:space:]]+$//')
      case "$description" in
        "" | ">" | ">-" | "|" | "|-" | null | Null | NULL | "~")
          # A block scalar, or a plain scalar that starts on the next line,
          # keeps its text on the following indented lines.
          description=$(awk '
            NR == 1 && $0 != "---" { exit }
            NR > 1 && $0 == "---" { exit }
            found && /^[[:space:]]+[^[:space:]]/ { print; exit }
            found { exit }
            NR > 1 && /^description:[[:space:]]*([>|]-?)?[[:space:]]*$/ { found = 1 }
          ' "$dir/SKILL.md")
          ;;
      esac
      if [ -z "$description" ]; then
        echo ${esc "the SKILL.md of ~/${target} on ${label} declares no description"} >&2
        failed=1
      fi
    fi
  '';

  published =
    target: label: name: isMobile:
    let
      entry = registered.${name} or null;
      upstream = if entry == null then { } else entry.upstream;
      skill = if entry == null then { } else entry.skill;
      src = inputOf (upstream.input or "");
      path = skill.path or "";
      license = skill.license or null;
      licenseInside = license != null && lib.hasPrefix "${path}/" license;
      licenseName = if license == null then "LICENSE-SOURCE" else baseNameOf license;
      excludeLicense = lib.optionalString (!licenseInside) "--exclude=${esc licenseName}";
    in
    if entry == null || src == null then
      ''
        echo ${esc "no registry entry or flake input to compare ~/${target} on ${label} against"} >&2
        failed=1
      ''
    else if isMobile && name != "find-docs" then
      lib.optionalString ((skill ? files) && sorted skill.files != sorted (selectedFiles.${name} or [ ]))
        ''
          echo ${esc "unexpected selected files for ${name}"} >&2
          failed=1
        ''
      + ''
        comparison="$dir"
        ${lib.optionalString (linkAliases ? ${name}) ''
          comparison=$(mktemp -d)
          cp -r --no-preserve=mode "$dir"/. "$comparison"/
          ${lib.concatMapStrings (link: ''
            if [ ! -L "$dir"/${esc link.path} ] || [ "$(readlink "$dir"/${esc link.path})" != ${esc link.target} ] || [ ! -f "$dir"/${esc link.path} ]; then
              echo ${esc "~/${target}/${link.path} on ${label} must resolve to ${link.target}"} >&2
              failed=1
            fi
            rm -f "$comparison"/${esc link.path}
          '') linkAliases.${name}}
        ''}
        if ! cmp -s "$dir"/${esc "${name}.md"} ${src}/${esc path}/SKILL.md \
          ${
            if skill ? files then
              ""
            else
              "|| ! diff -r ${excludeLicense} --exclude=SKILL.md --exclude=${esc "${name}.md"} \"$comparison\" ${src}/${esc path} >&2"
          }; then
          echo ${esc "the files of ~/${target} on ${label} differ from the pinned ${upstream.input} input"} >&2
          failed=1
        fi
        ${lib.optionalString (linkAliases ? ${name}) ''rm -rf "$comparison"''}
      ''
      + lib.optionalString (skill ? files) (
        lib.concatMapStrings (
          file:
          lib.optionalString (file != "SKILL.md") ''
            if ! diff -r "$dir"/${esc file} ${src}/${esc "${path}/${file}"} >&2; then
              echo ${esc "~/${target}/${file} differs from its pinned source"} >&2
              failed=1
            fi
          ''
        ) (skill.files or [ ])
      )
      + licenseCheck target label src license licenseName upstream
    else if name == "find-docs" then
      entriesCheck "~/${target} on ${label}" "$dir" [
        "LICENSE"
        "find-docs.md"
      ]
      + ''
        ctx7=${esc (lib.getExe (import ../packages/ctx7.nix { inherit pkgs; }))}
        if grep -Eq '\b(npx|npm install)\b' "$dir/find-docs.md" \
          || ! grep -qFx "$ctx7 library <name> \"<query>\" --json" "$dir/find-docs.md" \
          || ! grep -qFx "$ctx7 docs <libraryId> \"<query>\" --json" "$dir/find-docs.md"; then
          echo ${esc "~/${target} on ${label} must use the packaged Context7 CLI for lookup"} >&2
          failed=1
        fi
      ''
      + licenseCheck target label src license licenseName upstream
    else if (skill ? files) || selectedFiles ? ${name} then
      let
        files = selectedFiles.${name} or [ ];
      in
      lib.optionalString (sorted (skill.files or [ ]) != sorted files) ''
        echo ${esc "the registry must select exactly ${lib.concatStringsSep ", " (sorted files)} for ${name}, got: ${lib.concatStringsSep ", " (sorted (skill.files or [ ]))}"} >&2
        failed=1
      ''
      + entriesCheck "~/${target} on ${label}" "$dir" (files ++ [ licenseName ])
      + lib.concatMapStrings (file: ''
        if ! diff -r "$dir"/${esc file} ${src}/${esc "${path}/${file}"} >&2; then
          echo ${esc "~/${target}/${file} on ${label} differs from ${path}/${file} of the pinned ${upstream.input} input"} >&2
          failed=1
        fi
      '') files
      + licenseCheck target label src license licenseName upstream
    else
      ''
        if ! diff -r ${excludeLicense} "$dir" ${src}/${esc path} >&2; then
          echo ${esc "~/${target} on ${label} differs from ${path} of the pinned ${upstream.input} input"} >&2
          failed=1
        fi
      ''
      + licenseCheck target label src license licenseName upstream;

  licenseCheck =
    target: label: src: license: licenseName: upstream:
    if license == null then
      ''
        if ! grep -q 'MIT' "$dir/LICENSE-SOURCE" 2>/dev/null \
          || ! grep -qF ${esc (upstream.expectedRev or "missing")} "$dir/LICENSE-SOURCE"; then
          echo ${esc "~/${target} on ${label} has no license file upstream, so its LICENSE-SOURCE must name the MIT license and the pinned revision"} >&2
          failed=1
        fi
      ''
    else
      ''
        if ! cmp -s "$dir"/${esc licenseName} ${src}/${esc license}; then
          echo ${esc "the ${licenseName} of ~/${target} on ${label} differs from ${license} of its pinned input"} >&2
          failed=1
        fi
      '';

  designLenses =
    target: label:
    let
      src = inputOf (impeccable.input or "");
      refDir = impeccable.referencePath or "";
    in
    entriesCheck "~/${target} on ${label}" "$dir" [
      "LICENSE"
      "NOTICE.md"
      "SKILL.md"
      "references"
    ]
    + entriesCheck "~/${target}/references on ${label}" "$dir/references" (
      lensReferences ++ inTreeLensReferences
    )
    + lib.concatMapStrings (file: ''
      if ! cmp -s "$dir/references/${file}" ${../home/h82/agents/skills/design-lenses + "/${file}"}; then
        echo ${esc "the ${file} reference of ~/${target} on ${label} differs from its source"} >&2
        failed=1
      fi
    '') inTreeLensReferences
    + ''
      if ! cmp -s "$dir/SKILL.md" ${../home/h82/agents/skills/design-lenses/SKILL.md}; then
        echo ${esc "the SKILL.md of ~/${target} on ${label} differs from the in-tree design-lenses wrapper"} >&2
        failed=1
      fi
    ''
    + (
      if src == null then
        ''
          echo ${esc "no impeccable flake input to compare ~/${target} on ${label} against"} >&2
          failed=1
        ''
      else
        lib.concatMapStrings (file: ''
          if ! cmp -s "$dir/references"/${esc file} ${src}/${esc "${refDir}/${file}"}; then
            echo ${esc "~/${target}/references/${file} on ${label} differs from the pinned impeccable input"} >&2
            failed=1
          fi
        '') lensReferences
        + ''
          if ! cmp -s "$dir/LICENSE" ${src}/LICENSE || ! cmp -s "$dir/NOTICE.md" ${src}/NOTICE.md; then
            echo ${esc "the LICENSE or NOTICE.md of ~/${target} on ${label} differs from the pinned impeccable input"} >&2
            failed=1
          fi
        ''
    );

  mobileLenses =
    target: label:
    entriesCheck "~/${target} on ${label}" "$dir" [
      "SKILL.md"
      "references"
    ]
    + entriesCheck "~/${target}/references on ${label}" "$dir/references" mobileNames
    + ''
      if ! cmp -s "$dir/SKILL.md" ${../home/h82/agents/skills/mobile-lenses/SKILL.md}; then
        echo ${esc "the SKILL.md of ~/${target} on ${label} differs from the in-tree mobile-lenses router"} >&2
        failed=1
      fi
      nested=$(find -L "$dir/references" -iname SKILL.md -print)
      if [ -n "$nested" ]; then
        echo ${esc "~/${target} on ${label} has nested skill entry files:"} "$nested" >&2
        failed=1
      fi
      router="$dir"
    ''
    + lib.concatMapStrings (name: ''
      dir="$router/references/${name}"
      ${published "${target}/references/${name}" label name true}
    '') mobileNames;

  materialized =
    label: homeFiles: root: name:
    let
      target = "${root}/${name}";
    in
    ''
      dir=${homeFiles}/${target}
    ''
    + frontmatter target label name
    + (
      if name == "design-lenses" then
        designLenses target label
      else if name == "mobile-lenses" then
        mobileLenses target label
      else
        ''
          if ! cmp -s "$dir/SKILL.md" ${../home/h82/agents/skills}/${name}/SKILL.md; then
            echo ${esc "the router ~/${target} on ${label} differs from its source"} >&2
            failed=1
          fi
          nested=$(find -L "$dir/references" -iname SKILL.md -print)
          if [ -n "$nested" ]; then
            echo ${esc "nested skill entry files in ~/${target} on ${label}:"} "$nested" >&2
            failed=1
          fi
          router="$dir"
        ''
        + lib.concatMapStrings (member: ''
          dir="$router/references/${member}"
          ${published "${target}/references/${member}" label member true}
        '') groups.${name}
    );

  assertEntry =
    entry:
    let
      label = entry.name;
      userConfig = entry.user;
      homeFiles = userConfig.home-files or null;
    in
    lib.concatMapStrings (
      root: lib.concatMapStrings (name: homeFile label userConfig "${root}/${name}") allNames
    ) roots
    + lib.optionalString (homeFiles == null) ''
      echo ${esc "no materialized home-files on ${label}"} >&2
      failed=1
    ''
    + lib.optionalString (homeFiles != null) (
      lib.concatMapStrings (
        root: lib.concatMapStrings (name: materialized label homeFiles root name) allNames
      ) roots
    );

  pinCheck =
    upstream:
    let
      input = upstream.input or "";
      node = lock.nodes.${input} or { };
      lockedRev = node.locked.rev or "";
      originalRef = node.original.ref or node.original.rev or "";
    in
    ''
      if [ -z ${esc lockedRev} ] || [ ${esc (upstream.expectedRev or "")} != ${esc lockedRev} ]; then
        echo ${esc "the pinned ${input} revision drifted: the registry expects '${upstream.expectedRev or ""}', flake.lock resolved '${lockedRev}'"} >&2
        failed=1
      fi
      if [ ${esc (upstream.ref or "")} != ${esc originalRef} ]; then
        echo ${esc "the registry ref '${upstream.ref or ""}' of ${input} does not match the ref '${originalRef}' flake.lock recorded"} >&2
        failed=1
      fi
    '';
in
pkgs.runCommand "pinned-skills-tests" { } ''
  ${configurations.guard}
  failed=0

  ${lib.concatMapStrings pinCheck pinned}

  if [ ${esc (lib.concatStringsSep " " (sorted (lib.attrNames registered)))} != ${
    esc (lib.concatStringsSep " " (sorted (publishedNames ++ mobileNames)))
  } ]; then
    echo ${esc "the registry's skills must be exactly ${lib.concatStringsSep ", " (sorted (publishedNames ++ mobileNames))}"} >&2
    failed=1
  fi

  ${lib.concatMapStringsSep "\n" assertEntry configurations.userEntries}

  if [ "$failed" != "0" ]; then
    exit 1
  fi

  touch $out
''
