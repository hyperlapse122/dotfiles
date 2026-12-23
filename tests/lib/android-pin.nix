# What the macOS checks expect from the Android SDK pin, read from
# packages/android-sdk-repo.json rather than taken from the modules, so a
# module that picks the wrong images or API fails the checks. androidenv
# silently drops an ABI the pin lacks, so every pinned image must still
# carry its arm64 build.
{ lib }:
let
  pin = lib.importJSON ../../packages/android-sdk-repo.json;
in
{
  # Every pinned system image as { api, tag }: the Google APIs image of each
  # declared platform and the Android XR image on its own platform. A Mac must
  # build the arm64-v8a ABI of each, so the list is not filtered by ABI.
  arm64Images = lib.concatLists (
    lib.mapAttrsToList (api: tags: map (tag: { inherit api tag; }) (lib.attrNames tags)) pin.images
  );
}
