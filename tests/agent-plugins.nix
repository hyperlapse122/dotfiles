/*
  Check interface:

    import ./tests/agent-plugins.nix { inherit pkgs self; }

  Asserts that the Nix-owned agent plugin layer reaches user `h82` on every
  host this flake declares, and that each plugin's pin still names the revision this
  repository expects.

  The configuration list comes from `tests/lib/configurations.nix` rather than
  being written out, so a host added later is covered the day it is added
  instead of silently escaping the assertions, and the helper's guard fails the
  build when that list is empty. Every configuration shares `home/h82`, so the
  layer holds on all of them.

  What this check can and cannot reach:

  - The wiring's command sequence lives in the packaged `agent-plugin-sync`
    helper, not in the activation script, so its order, rollback, readback and
    pruning are proven by the `agent-plugin-sync` check, which
    drives the real script against a fake agent CLI. Asserting the order here
    would only re-read a string this check also builds.
  - What activation *materializes* is this check's job: that the entry exists,
    is ordered so a refusal cannot strand installPackages, hands the helper the
    pinned source rather than some other path, and names the version segment
    the lock actually resolved.
  - Each harness row keeps its links in a base of its own, because a sync
    prunes every other version in its base. The helper's manifest check also
    runs here, under --dry-run, against the pinned tree, which the
    `agent-plugin-sync` check's sandbox cannot see.

  The pin assertion compares two genuinely separate sources: `flake.lock`,
  which Nix writes, and the pin file in home/h82/agents/agent-plugin-pins.nix,
  which a person writes. A tag is mutable and a relock re-resolves the ref, so the tag
  alone is not a pin -- if upstream moves it, the lock's revision changes and
  this assertion goes red instead of the change arriving as a lock diff.
  Seeding both from the lock would compare a value with itself.

  What the segment comparison does and does not catch, established by mutation
  rounds rather than by reading it: changing the registry's `tag` without
  relocking turns it red for its own reason on every configuration, which is
  the drift it exists for. Changing `tagPrefix` leaves it green, because the prefix is
  stripped from both the registry's tag and the lock's ref -- both sides move
  together, so that axis is consistent by construction rather than guarded.
  Do not read the prefix as protected here.

  Every lookup carries an `or` fallback and every conditional block is behind
  `lib.optionalString`, so a mutation that removes a declaration reaches the
  builder as shell rather than failing evaluation on a null interpolation.

  The builder collects every failure instead of exiting at the first, so one
  red build names every broken assertion across every configuration.
*/
{
  pkgs,
  self,
  entries ? null,
}:
let
  inherit (pkgs) lib;

  esc = value: lib.escapeShellArg (toString value);

  executeActivation = import ./lib/agent-activation.nix { inherit pkgs; };
  syncTool = "${
    (import ../packages/agent-tools.nix { inherit pkgs; }).agentPluginSync
  }/bin/agent-plugin-sync";

  pins = import ../home/h82/agents/agent-plugin-pins.nix;
  lock = builtins.fromJSON (builtins.readFile ../flake.lock);

  # Every plugin the agent-plugins module syncs, with the flake input that
  # holds its tree, in the module's membership order.
  plugins = map facts [
    {
      name = "pstack";
      input = "pstack-plugin";
    }
  ];

  facts =
    plugin:
    let
      pin = pins.${plugin.name} or { };
      tagPrefix = pin.tagPrefix or "";
      lockNode = lock.nodes.${plugin.input} or { };
      originalRef = lockNode.original.ref or "";
    in
    plugin
    // {
      inherit pin originalRef;
      plugin = pin.plugin or "";
      marketplace = pin.marketplace or "";
      segment = lib.removePrefix tagPrefix (pin.tag or "");
      lockedRev = lockNode.locked.rev or "";
      lockSegment = lib.removePrefix tagPrefix originalRef;
      pinnedSource = toString (self.inputs.${plugin.input} or "");
    };

  configurations = import ./lib/configurations.nix { inherit pkgs self; };

  assertEntry =
    entry:
    let
      hostName = entry.name;
      userConfig = entry.user;

      # Compared against below so each harness's --cli flag can never silently
      # drift onto a different build than the one installed for the user.
      packagePath =
        pname: executable:
        let
          found = lib.lists.findFirst (p: (p.pname or "") == pname) null (userConfig.home.packages or [ ]);
        in
        if found == null then "" else "${found}/bin/${executable}";
      claudeCli = packagePath "claude-code" "claude";
      baseRoot = "${homeDir}/.local/share/agent-plugins";
      # Each row keeps its links in its own base, because a sync prunes every
      # other version in its base and would otherwise delete the other row's
      # rollback target.
      harnessChecks = plugin: [
        {
          name = "claude";
          pname = "claude-code";
          expectedCli = claudeCli;
          base = "${baseRoot}/${plugin.name}";
        }
        {
          name = "omp";
          pname = "omp";
          expectedCli = packagePath "omp" "omp";
          base = "${baseRoot}/${plugin.name}-omp";
        }
      ];

      retiredRows =
        map
          (
            row:
            row
            // {
              plugin = "compound-engineering";
              marketplace = "compound-engineering-plugin";
            }
          )
          [
            {
              harness = "claude";
              base = "${baseRoot}/compound-engineering";
            }
            {
              harness = "omp";
              base = "${baseRoot}/compound-engineering-omp";
            }
          ];

      activation = userConfig.home.activation.agentPlugins or null;
      script = if activation == null then "" else (activation.data or "");
      runsAfterPackages = lib.elem "installPackages" (
        if activation == null then [ ] else (activation.after or [ ])
      );

      # Home Manager resolves a file's destination from `target`, which only
      # defaults to the attribute name, so this compares resolved targets.
      homeDir = userConfig.home.homeDirectory or "";
      destination =
        plugin:
        if homeDir == "" || plugin.segment == "" then
          ""
        else
          "${homeDir}/.local/share/agent-plugins/${plugin.name}/${plugin.segment}";
      targeted =
        plugin:
        lib.any (file: destination plugin != "" && (file.target or "") == destination plugin) (
          lib.attrValues (userConfig.home.file or { })
        );

      activationAbsent = lib.optionalString (activation == null) ''
        echo 'missing home.activation.agentPlugins on ${hostName}' >&2
        failed=1
      '';

      activationPresent = lib.optionalString (activation != null) ''
        if [ ${esc (lib.boolToString runsAfterPackages)} != "true" ]; then
          echo 'home.activation.agentPlugins must run after installPackages on ${hostName}' >&2
          failed=1
        fi

        # The script is fed as a here-string, never piped from printf: grep -q
        # exits on its first match, and under the builder's pipefail the
        # writer's SIGPIPE then fails a pipeline that matched.
        if ! grep -qF '/bin/agent-plugin-sync' <<< ${esc script}; then
          echo 'the agentPlugins activation script must invoke the packaged sync helper on ${hostName}' >&2
          failed=1
        fi

        # Swallowing the exit status turns a refusal into a silent no-op.
        # Comment lines are stripped first, because the module documents why the
        # swallow is absent and matching that sentence would fail the honest
        # script.
        if grep -v '^[[:space:]]*#' <<< ${esc script} \
          | grep -E '(\|\|[[:space:]]*(true|:|echo)|;[[:space:]]*true|set \+e)' > /dev/null; then
          echo 'the agentPlugins activation script must not swallow the helper exit status on ${hostName}' >&2
          failed=1
        fi

        # --accept-command would run upstream-authored shell during activation.
        if grep -qF -- '--accept-command' <<< ${esc script}; then
          echo 'the agentPlugins activation script must never pass --accept-command on ${hostName}' >&2
          failed=1
        fi

        ${lib.concatMapStrings (plugin: ''
          ${lib.concatMapStrings (harness: ''
            block=$(blockForHarness ${esc script} ${esc plugin.plugin} ${esc harness.name})
            if [ -z "$block" ]; then
              echo "the agentPlugins activation script never syncs ${plugin.name} for ${harness.name} on ${hostName}" >&2
              failed=1
            fi

            # Read the flags the helper is actually invoked with, not merely
            # whether the script mentions a path somewhere: a script naming the
            # right source in a comment and handing the helper a different one
            # would pass.
            sourceArg=$(argValue "$block" source)
            if [ "$sourceArg" != ${esc plugin.pinnedSource} ]; then
              echo "the ${plugin.name} ${harness.name} helper must be handed the pinned plugin source on ${hostName}, got: '$sourceArg'" >&2
              failed=1
            fi

            segmentArg=$(argValue "$block" segment)
            if [ "$segmentArg" != ${esc plugin.lockSegment} ]; then
              echo "the ${plugin.name} ${harness.name} helper must be handed the locked tag's version segment on ${hostName}, got: '$segmentArg'" >&2
              failed=1
            fi

            baseArg=$(argValue "$block" base)
            if [ "$baseArg" != ${esc harness.base} ]; then
              echo "the ${plugin.name} ${harness.name} helper must keep its links in ${harness.base} on ${hostName}, got: '$baseArg'" >&2
              failed=1
            fi

            cliArg=$(argValue "$block" cli)
            if [ -z ${esc harness.expectedCli} ]; then
              echo 'missing ${harness.pname} in user packages on ${hostName}' >&2
              failed=1
            elif [ "$cliArg" != ${esc harness.expectedCli} ]; then
              echo "the ${harness.name} CLI's store path must match the ${harness.pname} package in home.packages on ${hostName}, got: '$cliArg'" >&2
              failed=1
            fi
          '') (harnessChecks plugin)}

          # Read from the rendered flags rather than the expected values above,
          # so a row that drifts onto Claude's base fails here as well.
          claudeBase=$(argValue "$(blockForHarness ${esc script} ${esc plugin.plugin} claude)" base)
          ompBase=$(argValue "$(blockForHarness ${esc script} ${esc plugin.plugin} omp)" base)
          if [ -z "$ompBase" ] || [ "$ompBase" = "$claudeBase" ]; then
            echo "the ${plugin.name} omp helper must keep its links in a base of its own on ${hostName}, got: '$ompBase'" >&2
            failed=1
          fi

          # The activation unit carries no session variables, so Claude Code's
          # declared environment tier has to be exported around its CLI.
          if ! grep -qF 'DISABLE_AUTOUPDATER=' <<< "$(blockForHarness ${esc script} ${esc plugin.plugin} claude)"; then
            echo 'the Claude ${plugin.name} sync must export the declared DISABLE_AUTOUPDATER on ${hostName}' >&2
            failed=1
          fi
        '') plugins}

        # The retired Compound Engineering rows must still be cleaned up; the
        # runtime contract below pins each row's base and marketplace.
        ${lib.concatMapStrings (row: ''
          block=$(blockForHarness ${esc script} compound-engineering ${esc row.harness})
          if ! grep -qF -- '--retire' <<< "$block"; then
            echo "the agentPlugins activation script never retires compound-engineering for ${row.harness} on ${hostName}" >&2
            failed=1
          fi
        '') retiredRows}
      '';

      symlinkPresent = lib.concatMapStrings (
        plugin:
        lib.optionalString (targeted plugin) ''
          echo 'Home Manager must not link ${destination plugin} on ${hostName}; the activation entry owns it' >&2
          failed=1
        ''
      ) plugins;
    in
    ''
      ${activationAbsent}${activationPresent}${symlinkPresent}
      ${executeActivation {
        mode = "plugins";
        inherit script;
        home = homeDir;
        contract =
          lib.concatMap (
            plugin:
            map (harness: {
              harness = harness.name;
              cli = harness.expectedCli;
              source = plugin.pinnedSource;
              inherit (harness) base;
              segment = plugin.lockSegment;
              inherit (plugin) plugin marketplace;
            }) (harnessChecks plugin)
          ) plugins
          ++ map (row: {
            inherit (row)
              harness
              base
              plugin
              marketplace
              ;
            cli = packagePath (if row.harness == "claude" then "claude-code" else "omp") (
              if row.harness == "claude" then "claude" else "omp"
            );
          }) retiredRows;
      }}
    '';
  userEntries = if entries == null then configurations.userEntries else entries;

in
pkgs.runCommand "agent-plugins-tests"
  {
    nativeBuildInputs = [
      pkgs.gnugrep
      pkgs.jq
    ];
  }
  ''
    set -x
    ${lib.optionalString (entries == null) configurations.guard}
    failed=0

    # Reads one flag's value out of a rendered activation script. The `|| true`
    # keeps a non-matching grep from aborting the builder under pipefail, so an
    # absent flag reaches its own assertion as an empty string.
    argValue() {
      printf '%s' "$1" | tr '\n' ' ' \
        | grep -oE -- "--$2[[:space:]]+[^[:space:]]+" | sed -n '1p' | awk '{print $2}' || true
    }

    # The activation script runs the helper once per plugin, so each plugin's
    # flags are read from the one invocation whose --plugin names it. An absent
    # invocation yields an empty block, which every flag assertion then reports.
    blocksFor() {
      printf '%s' "$1" | tr '\n' ' ' | sed 's|/bin/agent-plugin-sync|\n&|g' \
        | grep -E -- "--plugin[[:space:]]+'?$2'?([[:space:]]|$)" || true
    }
    blockForHarness() {
      blocksFor "$1" "$2" | grep -E -- "--harness[[:space:]]+'?$3'?([[:space:]]|$)" | sed -n '1p' || true
    }

    ${lib.concatMapStrings (plugin: ''
      if [ -z ${esc plugin.lockedRev} ]; then
        echo 'flake.lock records no revision for the ${plugin.input} input' >&2
        failed=1
      fi

      if [ -z ${esc plugin.originalRef} ]; then
        echo 'flake.lock records no tag for the ${plugin.input} input; the pin must name a release tag, not a branch' >&2
        failed=1
      fi

      # The lock is written by Nix; the expected revision is written by hand.
      expectedRev=${esc (plugin.pin.expectedRev or "")}
      if [ "$expectedRev" != ${esc plugin.lockedRev} ]; then
        echo "the pinned ${plugin.name} revision drifted: pin expects '$expectedRev', flake.lock resolved '${plugin.lockedRev}'" >&2
        failed=1
      fi

      # The segment must come from the tag the lock records, not from the
      # pin's own tag, or the comparison reads one source twice.
      if [ ${esc plugin.segment} != ${esc plugin.lockSegment} ]; then
        echo "the ${plugin.name} version segment '${plugin.segment}' does not match the locked tag's '${plugin.lockSegment}'" >&2
        failed=1
      fi

      # Each harness's manifest check against the pinned tree itself. --dry-run
      # stops after the refusals and runs no agent command.
      for harness in claude omp; do
        if ! ${syncTool} --dry-run --harness "$harness" --cli /nonexistent \
          --source ${esc plugin.pinnedSource} --base "$TMPDIR/dry-run-${plugin.name}-$harness" \
          --segment ${esc plugin.lockSegment} --plugin ${esc plugin.plugin} \
          --marketplace ${esc plugin.marketplace} > /dev/null; then
          echo "the $harness manifest check refuses the pinned ${plugin.name} source" >&2
          failed=1
        fi
      done
    '') plugins}

    ${lib.concatMapStringsSep "\n" assertEntry userEntries}

    if [ "$failed" != "0" ]; then
      exit 1
    fi

    touch $out
  ''
