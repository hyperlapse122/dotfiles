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
    tag = "v0.9.178";
    expectedRev = "5573a13cdde25c3aed1801699c0b2c3b94157a38";
    plugin = "pstack";
    marketplace = "pstack-claude";
  };
}
