{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  tools = import ../../../packages/agent-tools.nix { inherit pkgs; };
  merger = "${tools.agentSettings}/bin/agent-settings";
  settingsFile = "${config.home.homeDirectory}/.pi/agent/settings.json";

  # The same pstack pin the claude harness carries, so pi loads the
  # tree the other harnesses do. The spec names the revision the tag is
  # expected to point at rather than the mutable tag itself; the agent-plugins
  # check compares that revision against what flake.lock resolved, so a moved
  # upstream tag fails a check instead of arriving as a drift.
  pins = import ./agent-plugin-pins.nix;
  pstack = pins.pstack;
  pstackPrefix = "git:github.com/${pstack.upstream}";
  pstackSpec = "${pstackPrefix}@${pstack.expectedRev}";

  declared = pkgs.writeText "pi-declared-settings.json" (
    builtins.toJSON {
      # Trust every project without prompting. A decision already saved in
      # trust.json still takes precedence over this fallback.
      set.defaultProjectTrust = "always";
      # The prefix drops every earlier pstack entry -- the mutable ref a manual
      # `pi install` left behind -- and appends the pinned spec, so a bump
      # replaces the entry rather than joining a second one.
      prefixEntries = [
        {
          path = [ "packages" ];
          prefix = pstackPrefix;
          value = pstackSpec;
        }
      ];
    }
  );
in
{
  home.packages = [ inputs.pi.packages.${pkgs.system}.pi ];

  # Pi rewrites its own settings.json (`pi install`, saved preferences), so a
  # store link would block those writes; activation assigns the declared keys
  # and leaves the rest as pi wrote it. A failed merge stops the switch.
  home.activation.piSettings = lib.hm.dag.entryAfter [ "installPackages" ] ''
    if [[ ! -v DRY_RUN ]]; then
      ${merger} --label pi \
        --settings ${lib.escapeShellArg settingsFile} \
        --declared ${declared}
    fi
  '';
}
