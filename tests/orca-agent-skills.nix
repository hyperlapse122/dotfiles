# Checks the Orca agent skill tree against the pinned package's own manifest:
# every manifest skill plus agent-browser, nothing else, each SKILL.md byte for
# byte what Orca ships, and the Claude Code plugin and omp overlay beside them.
# Then checks the module that links the tree and runs its activation block in
# a scratch home where no Orca is running.
{ pkgs }:
let
  home = "/home/check";
  skillsDir = "${home}/.local/share/orca-agent-skills";
  module = import ../home/h82/orca.nix {
    inherit pkgs;
    config.home.homeDirectory = home;
    lib = pkgs.lib // {
      hm.dag.entryAfter = after: data: { inherit after data; };
    };
  };
  tree = module.home.file.".local/share/orca-agent-skills".source;
  inherit (tree) orca;
  helper = pkgs.lib.findFirst (
    p: (p.name or "") == "orca-agent-skills"
  ) (throw "the module installs no orca-agent-skills helper") module.home.packages;
  activation = pkgs.writeText "orca-agent-skills-activation" module.home.activation.orcaAgentSkills.data;
  linkedFiles = pkgs.writeText "orca-home-files.json" (
    builtins.toJSON (builtins.attrNames module.home.file)
  );
  resources =
    if pkgs.stdenv.hostPlatform.isDarwin then
      "${orca}/Applications/Orca.app/Contents/Resources"
    else
      "${orca}/opt/Orca/resources";
in
pkgs.runCommand "orca-agent-skills-tests" { nativeBuildInputs = [ pkgs.python3 ]; } ''
  python3 - ${tree} ${resources} ${pkgs.lib.escapeShellArg skillsDir} <<'PY'
  import hashlib, json, pathlib, sys

  tree, resources, skills_dir = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]), sys.argv[3]
  failures = []

  manifest = json.loads((resources / "skills/current-manifest.json").read_text())
  expected = {skill["name"]: skill["files"][0]["exactSha256"] for skill in manifest["skills"]}

  present = sorted(p.name for p in (tree / "skills").iterdir())
  if present != sorted([*expected, "agent-browser"]):
      failures.append(f"skills/ holds {present}, expected the manifest skills plus agent-browser")

  for name, digest in expected.items():
      skill = tree / "skills" / name / "SKILL.md"
      if not skill.is_file():
          continue
      if hashlib.sha256(skill.read_bytes()).hexdigest() != digest:
          failures.append(f"{name}/SKILL.md differs from the text Orca installs")

  browser = tree / "skills/agent-browser/SKILL.md"
  if not browser.is_file() or browser.read_bytes() != (resources / "skills/agent-browser/SKILL.md").read_bytes():
      failures.append("agent-browser/SKILL.md is not the copy Orca ships")

  for skill in sorted((tree / "skills").glob("*/SKILL.md")):
      lines = skill.read_text().splitlines()
      if not lines or lines[0] != "---" or "---" not in lines[1:]:
          failures.append(f"{skill.parent.name} has no frontmatter")
          continue
      front = lines[1:lines.index("---", 1)]
      for key in ("name", "description"):
          values = [line.split(":", 1)[1].strip() for line in front if line.startswith(f"{key}:")]
          if not values or not values[0]:
              failures.append(f"{skill.parent.name} has an empty {key}")

  plugin = json.loads((tree / ".claude-plugin/plugin.json").read_text())
  if plugin.get("name") != "orca-bundled-skills":
      failures.append(f"plugin.json names {plugin.get('name')!r}")

  overlay = (tree / "omp.yml").read_text()
  if overlay != f"skills:\n  customDirectories:\n    - {skills_dir}/skills\n":
      failures.append(f"omp.yml does not name the stable skills directory: {overlay!r}")

  if failures:
      sys.exit("\n".join(failures))
  PY

  python3 - ${helper}/bin/orca-agent-skills ${linkedFiles} ${pkgs.lib.escapeShellArg skillsDir} <<'PY'
  import json, re, sys

  helper, linked, skills_dir = sys.argv[1:]
  failures = []
  declared_path = re.search(r"--declared (\S+)", open(helper).read()).group(1)
  declared = json.load(open(declared_path))

  agents = {
      "claude": "CLAUDE_CODE_PLUGIN_DIRS",
      "claude-agent-teams": "CLAUDE_CODE_PLUGIN_DIRS",
      "opencode": "OPENCODE_CONFIG_CONTENT",
      "opencode2": "OPENCODE_CONFIG_CONTENT",
      "omp": "PI_CONFIG_FILES",
  }
  if {agent: sorted(variables) for agent, variables in declared.items()} != {a: [v] for a, v in agents.items()}:
      failures.append(f"the declaration sets {declared}")
  for agent, variables in declared.items():
      for value in variables.values():
          # Only the stable link, never the tree's store path, so a pin bump
          # leaves the stored values valid.
          if skills_dir not in value or "/nix/store" in value:
              failures.append(f"{agent} does not point at the stable path: {value}")
  if json.loads(declared["opencode"]["OPENCODE_CONFIG_CONTENT"]) != {"skills": {"paths": [f"{skills_dir}/skills"]}}:
      failures.append("the OpenCode config does not name the stable skills directory")

  for path in json.load(open(linked)):
      if re.match(r"\.(claude|config/opencode|omp/agent|agents)/skills(/|$)", path):
          failures.append(f"the module links into a harness skill root: {path}")

  if failures:
      sys.exit("\n".join(failures))
  PY

  # No Orca runs in the sandbox, so the real helper must leave everything
  # alone and say so; an activation block that never runs it prints nothing.
  export HOME="$TMPDIR/home"
  mkdir -p "$HOME"
  bash -euo pipefail ${activation} > activation.out 2>&1 || { cat activation.out; exit 1; }
  grep -q 'Orca is not running' activation.out || { echo "the activation block did not run the helper:"; cat activation.out; exit 1; }
  touch "$out"
''
