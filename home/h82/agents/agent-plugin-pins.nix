# Neutral source pin metadata for agent plugins: what a plugin is and where it
# comes from, with no opinion about which agent gets it. `tag` is the pin;
# `expectedRev` is the revision that tag is expected to name, because a git tag
# is mutable and a relock re-resolves the ref rather than the revision.
# tests/agent-plugins.nix compares expectedRev against what flake.lock actually
# recorded, so a re-pointed upstream tag fails a check instead of arriving as a
# lock diff.
{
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
