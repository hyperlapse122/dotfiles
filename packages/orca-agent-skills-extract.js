'use strict';
// Writes every skill in an Orca package's bundled skill manifest as
// <out>/skills/<name>/SKILL.md. Orca keeps the installed text inside a main
// process chunk whose file name carries a build hash, so the chunk is found by
// prefix and its export is found by shape. Every written file must hash to the
// manifest's exactSha256, which ties the tree to the pinned release and fails
// the build when a release changes either side.

const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');

function fail(message) {
  console.error(`orca-agent-skills: ${message}`);
  process.exit(1);
}

const [resources, out] = process.argv.slice(2);
if (!resources || !out) fail('usage: orca-agent-skills-extract.js <resources-dir> <out-dir>');

const chunkDir = path.join(resources, 'app.asar.unpacked', 'out', 'main', 'chunks');
const chunks = fs.readdirSync(chunkDir).filter((name) => /^bundled-skill-filesystem-.*\.js$/.test(name));
if (chunks.length !== 1) fail(`expected one bundled-skill-filesystem chunk in ${chunkDir}, found ${chunks.length}`);

const exported = require(path.join(chunkDir, chunks[0]));
const candidates = Object.values(exported)
  .filter(Array.isArray)
  .flat()
  .filter((entry) => entry && typeof entry.name === 'string' && typeof entry.text === 'string');
if (candidates.length === 0) fail(`${chunks[0]} exports no {name, text} skill list`);

const manifest = JSON.parse(fs.readFileSync(path.join(resources, 'skills', 'current-manifest.json'), 'utf8'));
if (!Array.isArray(manifest.skills) || manifest.skills.length === 0) fail('the skill manifest lists no skills');

const sha256 = (text) => crypto.createHash('sha256').update(text).digest('hex');

for (const skill of manifest.skills) {
  if (!/^[a-z0-9][a-z0-9-]*$/.test(skill.name)) fail(`unexpected skill name ${JSON.stringify(skill.name)}`);
  for (const file of skill.files) {
    if (file.path !== 'SKILL.md') fail(`${skill.name} ships ${file.path}, which this extractor does not know how to find`);
    const match = candidates.find((entry) => entry.name === skill.name && sha256(entry.text) === file.exactSha256);
    if (!match) fail(`no bundled text for ${skill.name}/SKILL.md matches the manifest hash`);
    const dir = path.join(out, 'skills', skill.name);
    fs.mkdirSync(dir, { recursive: true });
    fs.writeFileSync(path.join(dir, 'SKILL.md'), match.text);
  }
}
