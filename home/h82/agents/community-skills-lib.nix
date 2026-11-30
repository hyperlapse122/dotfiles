# Turns the community skill registry's entries into skill directories, one
# derivation per skill, keyed by skill name. The registry is a list of
# objects; each pins a GitHub repository at one commit and one content hash:
#
#   owner, repo   the source repository
#   rev           the full 40-character commit
#   hash          the SRI sha256 of that commit's tree, as fetchFromGitHub checks it
#   name          the skill's name, which is also its directory in every skill root
#   path          the directory of the skill inside the repository
#   license       a license file in the repository, or
#   licenseNote   text saying where the license is declared (or that none is);
#                 exactly one of the two
#
# The fetcher is a parameter so a check can hand the builder a local tree
# instead of fetching from GitHub.
{
  lib,
  pkgs,
  fetch ?
    entry:
    pkgs.fetchFromGitHub {
      inherit (entry)
        owner
        repo
        rev
        hash
        ;
    },
}:
entries:
let
  esc = lib.escapeShellArg;
  required = [
    "owner"
    "repo"
    "rev"
    "hash"
    "name"
    "path"
  ];

  describe = entry: "${entry.owner or "?"}/${entry.repo or "?"} (${entry.name or "?"})";
  reject = entry: reason: throw "community-skills: ${describe entry}: ${reason}";

  # A path from the registry is joined to a store path and, for a name, becomes
  # a link in every skill root, so it must stay inside the directory it names.
  insideTree =
    path: path != "" && !(lib.hasPrefix "/" path) && !(lib.elem ".." (lib.splitString "/" path));

  validate =
    entry:
    let
      missing = lib.filter (key: !(entry ? ${key}) || !(builtins.isString entry.${key})) required;
      license = entry.license or null;
      note = entry.licenseNote or null;
    in
    if missing != [ ] then
      reject entry "missing or non-string ${lib.concatStringsSep ", " missing}"
    else if builtins.match "[0-9a-f]{40}" entry.rev == null then
      reject entry "rev must be a full 40-character commit hash, not a branch or tag"
    else if builtins.match "sha256-[A-Za-z0-9+/]{43}=" entry.hash == null then
      reject entry "hash must be an SRI sha256 value"
    else if builtins.match "[a-z0-9][a-z0-9-]*" entry.name == null then
      reject entry "name may hold only lowercase letters, digits and hyphens"
    else if !insideTree entry.path then
      reject entry "path must be a relative path inside the repository"
    else if (license == null) == (note == null) then
      reject entry "give exactly one of license and licenseNote"
    else if license != null && !(builtins.isString license && insideTree license) then
      reject entry "license must be a relative path inside the repository"
    else if note != null && !(builtins.isString note && note != "") then
      reject entry "licenseNote must be non-empty text"
    else
      entry;

  render =
    entry:
    let
      source = fetch entry;
      directory = "${source}/${entry.path}";
      license = entry.license or null;
      licenseInside = license != null && lib.hasPrefix "${entry.path}/" license;
    in
    pkgs.runCommand "community-skill-${entry.name}" { } ''
      if [ ! -f ${esc "${directory}/SKILL.md"} ]; then
        echo ${esc "community-skills: ${describe entry}: no SKILL.md at ${entry.path}"} >&2
        exit 1
      fi
      mkdir -p "$out"
      cp -r --no-preserve=mode ${esc directory}/. "$out/"
      ${lib.optionalString (license != null && !licenseInside) ''
        cp --no-preserve=mode ${esc "${source}/${license}"} "$out"/${esc (baseNameOf license)}
      ''}
      ${lib.optionalString (license == null) ''
        printf '%s\n' ${esc "${entry.licenseNote}. Source: github:${entry.owner}/${entry.repo} at ${entry.rev}."} > "$out/LICENSE-SOURCE"
      ''}
    '';

  # listToAttrs keeps one of two entries with the same name, so a duplicate
  # would silently drop a skill.
  names = map (entry: entry.name or "") entries;
  duplicates = lib.unique (lib.filter (name: lib.count (other: other == name) names > 1) names);
in
lib.throwIf (duplicates != [ ])
  "community-skills: the skill name(s) ${lib.concatStringsSep ", " duplicates} appear more than once"
  (
    lib.listToAttrs (
      map (entry: lib.nameValuePair (validate entry).name (render (validate entry))) entries
    )
  )
