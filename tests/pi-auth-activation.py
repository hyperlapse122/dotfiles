"""Execute the piAuth activation block in a scratch HOME.

  pi-auth-activation.py SCRIPT HOME KEY_FILE BASH

SCRIPT is the block, HOME the home directory it was rendered for, and KEY_FILE
the synthetic_api_key path the host publishes. The block must replace
~/.pi/agent/auth.json whole with one read-only `synthetic` API-key entry whose
`!command` prints the published key, drop every other entry, replace a planted
symlink instead of writing through it, leave no staged file, rerun over its own
read-only file, and do nothing on a dry run.
"""
import json
import os
import stat
import subprocess
import sys
import tempfile
from pathlib import Path

script_path, original_home, key_file, bash = sys.argv[1:]
script = Path(script_path).read_text()
assert original_home.startswith('/') and original_home != '/', 'unsafe home replacement'
assert original_home in script, 'the block does not write under the home directory'

with tempfile.TemporaryDirectory() as directory:
    root = Path(directory)
    home = root / 'home'
    agent = home / '.pi/agent'
    auth = agent / 'auth.json'
    block = root / 'block.sh'
    block.write_text(script.replace(original_home, str(home)))

    def run(**extra):
        env = {key: value for key, value in os.environ.items() if key != 'DRY_RUN'}
        env.update(HOME=str(home), **extra)
        result = subprocess.run([bash, '-euo', 'pipefail', str(block)], env=env, cwd=root,
                                capture_output=True, text=True)
        assert result.returncode == 0, result.stderr

    def check():
        assert auth.is_file() and not auth.is_symlink(), 'auth.json is not a regular file'
        assert stat.S_IMODE(auth.stat().st_mode) == 0o400, 'auth.json is not read-only'
        assert sorted(p.name for p in agent.iterdir()) == ['auth.json'], 'a staged file was left behind'
        document = json.loads(auth.read_text())
        assert list(document) == ['synthetic'], f'auth.json holds more than synthetic: {list(document)}'
        entry = document['synthetic']
        assert entry['type'] == 'api_key', entry
        command = entry['key']
        assert command.startswith('!') and key_file in command, 'the key is not a command reading the key file'
        assert 'FAKE-CANARY' not in auth.read_text()
        fake = root / 'synthetic_api_key'
        fake.write_text('FAKE-CANARY synthetic\n')
        printed = subprocess.run(command[1:].replace(key_file, str(fake)), shell=True,
                                 capture_output=True, text=True)
        assert printed.returncode == 0 and printed.stdout.strip() == 'FAKE-CANARY synthetic', printed

    agent.mkdir(parents=True)
    auth.write_text(json.dumps({'anthropic': {'type': 'oauth', 'access': 'stale'},
                                'synthetic': {'type': 'api_key', 'key': 'stale'}}))
    auth.chmod(0o400)
    run()
    check()

    run()
    check()

    elsewhere = root / 'elsewhere.json'
    elsewhere.write_text('{}')
    auth.unlink()
    auth.symlink_to(elsewhere)
    run()
    check()
    assert elsewhere.read_text() == '{}', 'the block wrote through a planted symlink'

    auth.chmod(0o600)
    auth.write_text('{"hand": {}}')
    run(DRY_RUN='1')
    assert auth.read_text() == '{"hand": {}}', 'a dry run changed auth.json'
