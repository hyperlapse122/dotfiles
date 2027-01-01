"""Exercise Darwin provisioning with fake tools; never change the host."""
import contextlib
import importlib.util
import json
import os
from pathlib import Path
import pwd
import shutil
import subprocess
import sys
import tempfile
import unittest
import unittest.mock
from unittest.mock import patch

XCODE = Path(sys.argv[1])
ACTIVATIONS = Path(sys.argv[2]) if len(sys.argv) > 2 else None
sys.argv[1:] = []
spec = importlib.util.spec_from_file_location('macos_xcode', XCODE)
x = importlib.util.module_from_spec(spec)
spec.loader.exec_module(x)


class Provisioning(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.bin = self.root / 'bin'
        self.bin.mkdir()
        self.log = self.root / 'log'
        self.env = os.environ | {'PATH': str(self.bin) + ':' + os.environ['PATH'],
                                 'HOME': str(self.root), 'LOG': str(self.log),
                                 'HOMEBREW_PREFIX': str(self.root / 'homebrew')}

    def stub(self, name, body):
        p = self.bin / name
        p.write_text('#!' + sys.executable + '\n' + body)
        p.chmod(0o755)

    def identity(self):
        p = self.root / 'key.txt'
        p.write_text('fake identity')
        p.chmod(0o600)
        return p

    def test_account_environment_and_identity(self):
        self.stub('sops', '''import json, os, sys
assert sys.argv[1:4] == ['--decrypt', '--output-type', 'json']
assert sys.argv[4].endswith('/apple-account.yaml')
assert os.environ['SOPS_AGE_KEY_FILE'].endswith('/key.txt')
assert 'XCODES_PASSWORD' not in os.environ
print(json.dumps({'username': 'fake-user', 'password': 'fake-password'}))
''')
        self.stub('xcodes', '''import json, os, signal, sys, time
from pathlib import Path
assert os.environ['XCODES_USERNAME'] == 'fake-user'
assert os.environ['XCODES_PASSWORD'] == 'fake-password'
assert all('fake-' not in a for a in sys.argv)
cookie_directory = os.environ.get('XCODES_ARIA2_COOKIE_DIR')
with open(os.environ['LOG'], 'w') as log:
    json.dump({'args': sys.argv[1:], 'cookie_directory': cookie_directory, 'pid': os.getpid()}, log)
if os.environ.get('INTERRUPT_XCODES_INSTALL') == '1':
    (Path(cookie_directory) / 'cookies').write_text('fake-cookie')
    os.kill(os.getppid(), signal.SIGTERM)
    time.sleep(3)
# Deliberately echo the fake credentials to test redaction.
print('fake-user fake-password')
''')
        identity = self.identity()
        source = self.root / 'apple-account.yaml'
        source.write_text('fake ciphertext')
        owner = pwd.getpwuid(os.getuid()).pw_name
        @contextlib.contextmanager
        def terminal():
            with open(os.devnull, 'rb') as f:
                yield f, {}
        stable = {'name': 'Xcode', 'version': {'number': '26.0', 'build': 'S123', 'release': {'release': 1}}, 'requires': '26.0'}
        release = {'name': 'Xcode', 'version': {'number': '27.0', 'build': 'A123', 'release': {'beta': 2}}, 'requires': '26.0'}
        catalog = [stable, release]
        import io
        out = io.StringIO()
        installed = self.root / 'Xcode-26.0.0.app'
        run_interactive = x.run_interactive
        def install_only(argv, **kwargs):
            if '/usr/bin/xcode-select' in argv:
                raise AssertionError('the stable Xcode is already selected')
            return run_interactive(argv, **kwargs)
        candidate = self.root / 'Xcode.app'
        with patch.dict(os.environ, self.env), patch.object(x, 'terminal_input', terminal):
            with contextlib.redirect_stdout(out), patch.object(x, 'fetch_catalog', return_value=catalog), patch.object(x, 'host_version', return_value='26.0'), patch.object(x, 'installed_candidate', side_effect=[installed, None, candidate]), patch.object(x, 'verify_candidate') as verify, patch.object(x, 'run_command', return_value=subprocess.CompletedProcess([], 0, str(installed / 'Contents/Developer'))), patch.object(x, 'run_interactive', side_effect=install_only):
                x.update(source, identity, owner)
                self.assertEqual(verify.call_args_list, [unittest.mock.call(installed), unittest.mock.call(candidate)])
                self.assertIn('Xcode 26.0 (S123) is ready.', out.getvalue())
            install_call = json.loads(self.log.read_text())
            self.assertEqual(install_call['args'][:2], ['install', '27.0 Beta 2'])
            self.assertNotIn('--no-aria2', install_call['args'])
            self.assertFalse(Path(install_call['cookie_directory']).exists())
            self.assertNotIn('fake-password', out.getvalue())
            self.assertNotIn('fake-user', out.getvalue())
            with (
                patch.dict(os.environ, {'INTERRUPT_XCODES_INSTALL': '1'}),
                patch.object(x, 'fetch_catalog', return_value=catalog),
                patch.object(x, 'host_version', return_value='26.0'),
                patch.object(x, 'installed_candidate', return_value=None),
                contextlib.redirect_stdout(out),
                self.assertRaises(KeyboardInterrupt),
            ):
                x.update(source, identity, owner)
            interrupted_call = json.loads(self.log.read_text())
            self.assertFalse(Path(interrupted_call['cookie_directory']).exists())
            with self.assertRaises(ProcessLookupError):
                os.kill(interrupted_call['pid'], 0)
            self.log.unlink()
            for mode in (0o644, 0o400):
                identity.chmod(mode)
                with self.assertRaises(x.XcodeError):
                    x.read_account(source, identity, owner)
            identity.chmod(0o600)
            with patch.object(x.pwd, 'getpwnam', return_value=type('User', (), {'pw_uid': os.getuid() + 1})()):
                with self.assertRaises(x.XcodeError):
                    x.read_account(source, identity, owner)
            link = self.root / 'link'
            link.symlink_to(identity)
            with self.assertRaises(x.XcodeError):
                x.read_account(source, link, owner)
            self.assertFalse(self.log.exists())
            # Activation names the file by its store path; flake evaluation
            # already copies the ciphertext there.
            self.assertEqual(x.read_account(Path('/nix/store/fake/apple-account.yaml'), identity, owner),
                             {'username': 'fake-user', 'password': 'fake-password'})

    def test_release_selection_and_first_launch(self):
        def release(n, channel, seq=1):
            return {'name': 'Xcode', 'version': {'number': n, 'build': 'A1', 'release': {channel: seq}}, 'requires': '26.0'}
        def channels(catalog):
            return [(r['version']['number'], r['version']['release']) for r in x.releases(catalog)]
        self.assertEqual(channels([release('26.0','release'), release('25.0','gm'), release('27.0','beta'), release('27.0','rc')]),
                         [('26.0', {'release': 1}), ('27.0', {'rc': 1})])
        self.assertEqual(channels([release('26.0','gm'), release('26.0','beta', 3)]), [('26.0', {'gm': 1})])
        with self.assertRaises(x.XcodeError):
            x.releases([release('27.0','beta')])
        events = []
        def run(args, **kwargs):
            events.append(args)
            code = 1 if args[-1] == '-checkFirstLaunchStatus' and len(events) == 3 else 0
            return subprocess.CompletedProcess(args, code, '/fake/tool')
        with patch.object(x, 'run_command', side_effect=run), patch.object(x, 'run_interactive', side_effect=lambda args, **kw: events.append(args)):
            x.verify_candidate(Path('/fake/Xcode.app'))
        self.assertLess(next(i for i,e in enumerate(events) if '-license' in e), next(i for i,e in enumerate(events) if '-runFirstLaunch' in e))
        self.assertEqual(sum('-checkFirstLaunchStatus' in e for e in events), 2)
        self.assertTrue(any('--show-sdk-path' in e for e in events))

    @unittest.skipUnless(ACTIVATIONS, 'activation declarations supplied by darwin-config')
    def test_activation_calls(self):
        import re
        for entry in json.loads(ACTIVATIONS.read_text()):
            self.log.write_text('')
            # nix-darwin's activate starts with `cd /`, so a step that asks git
            # for the checkout gets no repository, as the real git reports.
            self.stub('git', "import os, sys\nfrom pathlib import Path\nd=Path.cwd()\nwhile not (d/'.git').exists():\n if d==d.parent: sys.exit('fatal: not a git repository (or any of the parent directories): .git')\n d=d.parent\nprint(d)")
            self.stub('sudo', "import os, sys\na=sys.argv[1:]\nwhile a and a[0].startswith('--'): a=a[1:]\nos.execvpe(a[0],a,os.environ)")
            self.stub('macos-xcode', '''import json, os, sys
with open(os.environ['LOG'], 'a') as log:
    print(json.dumps({'args': sys.argv[1:], 'ca': os.environ.get('SSL_CERT_FILE')}), file=log)
''')
            lines = entry['text'].splitlines()
            blocks = []
            for i,line in enumerate(lines):
                if 'xcodeSource=' in line or '/bin/macos-xcode' in line:
                    block = [line]
                    j=i+1
                    while j < len(lines):
                        block.append(lines[j])
                        if not lines[j].rstrip().endswith(chr(92)): break
                        j+=1
                    blocks.append('\n'.join(block))
            script='\n'.join(blocks)
            script=re.sub(r'/nix/store/[^ /]+/bin/git', 'git', script)
            script=script.replace('/usr/bin/sudo', 'sudo')
            script=script.replace('/usr/bin/env', 'env')
            script=re.sub(r'/nix/store/[^ /]+/bin/macos-xcode', 'macos-xcode', script)
            env = dict(self.env)
            env.pop('SSL_CERT_FILE', None)
            result=subprocess.run(['bash','-euc',script],env=env,capture_output=True,cwd='/')
            self.assertEqual(result.returncode,0,result.stderr)
            records=self.log.read_text().splitlines()
            xcodes=[json.loads(line) for line in records if line.startswith('{')]
            self.assertEqual(len(xcodes),0 if entry['bootstrap'] else 1)
            if xcodes:
                args=xcodes[0]['args']
                self.assertEqual(xcodes[0]['ca'], '/etc/ssl/nix-config/ca-certificates.crt' if entry['tlsInspection'] else None)
                self.assertEqual(args, ['--source', entry['source'], '--identity', entry['home']+'/.config/nix-config/age/key.txt', '--owner',entry['owner']])



unittest.main()
