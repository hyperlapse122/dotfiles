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
    tag = "v1.0.1";
    expectedRev = "fb2adaf520ca8d6094dc15c3c3e30d0478d51687";
    plugin = "pstack";
    marketplace = "pstack-claude";
  };
}
