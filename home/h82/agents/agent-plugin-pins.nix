# Neutral source pin metadata for agent plugins: what a plugin is and where it
# comes from, with no opinion about which agent gets it. `tag` is the pin;
# `expectedRev` is the revision that tag is expected to name, because a git tag
# is mutable and a relock re-resolves the ref rather than the revision.
# tests/agent-plugins.nix compares expectedRev against what flake.lock actually
# recorded, so a re-pointed upstream tag fails a check instead of arriving as a
# lock diff.
{
  compound-engineering = {
    upstream = "EveryInc/compound-engineering-plugin";
    # Upstream interleaves several tag trains in one namespace, so resolution
    # filters on this prefix. Stripping it from `tag` also yields the version
    # segment the materialized path is keyed by.
    tagPrefix = "compound-engineering-";
    tag = "compound-engineering-v3.40.0";
    expectedRev = "fee989473c030702c76a8e3e9df69f06cf49fb85";
    # Read from the source's own manifests, never invented here: the install
    # identifier is `<plugin>@<marketplace>`.
    plugin = "compound-engineering";
    marketplace = "compound-engineering-plugin";
  };

  pstack = {
    upstream = "michael-denyer/pstack-claude";
    # Upstream tags only its releases, as v<version>.
    tagPrefix = "v";
    tag = "v0.9.176";
    expectedRev = "73c70134789c5a8825e85b7f7ac27728ab8d13a7";
    plugin = "pstack";
    marketplace = "pstack-claude";
  };
}
