# `orca-agent-skills`: applies a declaration of per-agent launch environment
# variables to the running Orca. It runs scripts/orca-agent-skills.js in the
# pinned Orca's own Electron, in Node mode, as the bundled CLI does, so the
# runtime client it loads always matches the app it talks to.
{
  pkgs,
  declared,
  orca ? import ./orca.nix { inherit pkgs; },
}:
let
  isDarwin = pkgs.stdenv.hostPlatform.isDarwin;
  resources =
    if isDarwin then
      "${orca}/Applications/Orca.app/Contents/Resources"
    else
      "${orca}/opt/Orca/resources";
  # The unwrapped binary: the Linux launcher wrapper adds GUI flags that are
  # not valid Node arguments.
  electron =
    if isDarwin then
      "${orca}/Applications/Orca.app/Contents/MacOS/Orca"
    else
      "${orca}/opt/Orca/orca-ide";
in
pkgs.writeShellApplication {
  name = "orca-agent-skills";
  text = ''
    ELECTRON_RUN_AS_NODE=1 exec ${electron} ${../scripts/orca-agent-skills.js} \
      --orca-out ${resources}/app.asar.unpacked/out \
      --declared ${declared}
  '';
}
