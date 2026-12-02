'use strict';
// Sets the declared per-agent launch environment variables in the running
// Orca through Orca's own runtime client, the way Orca's CLI changes settings.
// Orca validates, stores, and broadcasts each change itself, so this never
// touches Orca's profile database and leaves every other variable, argument,
// and setting as Orca has it. With no reachable runtime it changes nothing:
// the values name a stable path, so they stay correct once written.
//
// Usage: orca-agent-skills.js --orca-out <app.asar.unpacked/out> --declared <file>
// The declaration maps an Orca agent id to environment variable names and
// their values.

const fs = require('node:fs');
const path = require('node:path');

function fail(message) {
  console.error(`orca-agent-skills: ${message}`);
  process.exit(1);
}

function parseArgs(argv) {
  const args = {};
  for (let i = 0; i < argv.length; i += 2) {
    const flag = argv[i];
    if ((flag !== '--orca-out' && flag !== '--declared') || i + 1 >= argv.length) {
      fail('usage: orca-agent-skills.js --orca-out <dir> --declared <file>');
    }
    args[flag.slice(2)] = argv[i + 1];
  }
  if (!args['orca-out'] || !args.declared) fail('usage: orca-agent-skills.js --orca-out <dir> --declared <file>');
  return args;
}

function readDeclaration(file) {
  let declared;
  try {
    declared = JSON.parse(fs.readFileSync(file, 'utf8'));
  } catch (error) {
    fail(`cannot read the declaration ${file}: ${error.message}`);
  }
  const isObject = (value) => value !== null && typeof value === 'object' && !Array.isArray(value);
  if (!isObject(declared)) fail('the declaration must map agent ids to variables');
  const entries = [];
  for (const [agent, variables] of Object.entries(declared)) {
    if (!/^[a-z0-9][a-z0-9-]*$/.test(agent) || !isObject(variables)) fail(`invalid entry for agent ${JSON.stringify(agent)}`);
    for (const [name, value] of Object.entries(variables)) {
      if (!/^[A-Za-z_][A-Za-z0-9_]*$/.test(name) || typeof value !== 'string') {
        fail(`invalid variable ${JSON.stringify(name)} for agent ${agent}`);
      }
      entries.push({ agent, name, value });
    }
  }
  return entries;
}

async function main() {
  if (typeof process.getuid === 'function' && process.getuid() === 0) fail('run as the Orca user, not root');
  const args = parseArgs(process.argv.slice(2));
  const entries = readDeclaration(args.declared);

  const { RuntimeClient } = require(path.join(args['orca-out'], 'cli', 'runtime', 'client.js'));
  // Null pairing code and environment keep the client on this machine's
  // runtime even when the shell selects a remote Orca.
  const client = new RuntimeClient(undefined, 60_000, null, null);
  if (!(await client.getOfflineRuntimeAdmission()).reachable) {
    console.log('orca-agent-skills: Orca is not running, so its agent skill settings were left as they are. Run orca-agent-skills once Orca is open.');
    return;
  }
  for (const { agent, name, value } of entries) {
    try {
      await client.call('settings.mutateAgentLaunch', { type: 'environment-set', agent, name, value }, { timeoutMs: 10_000 });
    } catch (error) {
      fail(`Orca rejected ${name} for ${agent}: ${error.message}`);
    }
  }
}

main().catch((error) => fail(error.message));
