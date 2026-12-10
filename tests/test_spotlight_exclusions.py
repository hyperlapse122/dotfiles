"""Exercise the packaged macos-spotlight-exclusions against a fixture plist.

Usage: test_spotlight_exclusions.py <macos-spotlight-exclusions>

Every case runs the packaged tool against a temporary copy of a Spotlight
configuration. A killall stub first on PATH records each restart instead of
signalling a real mds, so the cases assert both the resulting Exclusions array
and whether the run asked Spotlight to reload.
"""
import os
from pathlib import Path
import plistlib
import stat
import subprocess
import sys
import tempfile
import unittest

TOOL = Path(sys.argv[1])
sys.argv[1:] = []

OURS = ['/Users/me/src', '/Users/me/Library/Application Support/Claude']
FOREIGN = '/Volumes/External/Downloads'

STUB = '''#!/bin/sh
printf '%s\\n' "$*" >> "$CALLS"
'''


class Case(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.root = Path(self.directory.name)
        self.plist = self.root / 'VolumeConfiguration.plist'
        self.calls = self.root / 'calls'
        self.bin = self.root / 'bin'
        self.bin.mkdir()
        stub = self.bin / 'killall'
        stub.write_text(STUB)
        stub.chmod(0o755)
        self.write({'Exclusions': [], 'Stores': {'A': {'PartialPath': '/'}}})

    def write(self, document, fmt=plistlib.FMT_XML):
        self.plist.write_bytes(plistlib.dumps(document, fmt=fmt, sort_keys=False))
        self.plist.chmod(0o600)

    def read(self):
        return plistlib.loads(self.plist.read_bytes())

    def run_tool(self, *arguments, path=None):
        environment = dict(os.environ)
        environment['PATH'] = str(self.bin) if path is None else path
        environment['CALLS'] = str(self.calls)
        return subprocess.run(
            [str(TOOL), *arguments], capture_output=True, text=True, env=environment, check=False)

    def restarts(self):
        if not self.calls.exists():
            return []
        return self.calls.read_text().splitlines()

    def test_adds_missing_paths_and_restarts(self):
        run = self.run_tool('--plist', str(self.plist), *OURS)
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertEqual(self.read()['Exclusions'], OURS)
        self.assertEqual(run.stderr.splitlines(),
                         [f'macos-spotlight-exclusions: excluded {path}' for path in OURS])
        self.assertEqual(self.restarts(), ['mds'])

    def test_second_run_is_silent(self):
        self.run_tool('--plist', str(self.plist), *OURS)
        self.assertEqual(self.restarts(), ['mds'])
        again = self.run_tool('--plist', str(self.plist), *OURS)
        self.assertEqual(again.returncode, 0)
        self.assertEqual(again.stdout, '')
        self.assertEqual(again.stderr, '')
        self.assertEqual(self.read()['Exclusions'], OURS)
        self.assertEqual(self.restarts(), ['mds'])

    def test_keeps_entries_it_does_not_own(self):
        foreign = [FOREIGN, {'path': '/Volumes/Other/x', 'pathType': 'user'}]
        self.write({'Exclusions': foreign + OURS[:1]})
        run = self.run_tool('--plist', str(self.plist), *OURS)
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertEqual(self.read()['Exclusions'], foreign + OURS)
        self.assertEqual(run.stderr.splitlines(),
                         [f'macos-spotlight-exclusions: excluded {OURS[1]}'])

    def test_binary_plist_stays_binary(self):
        self.write({'Exclusions': []}, fmt=plistlib.FMT_BINARY)
        run = self.run_tool('--plist', str(self.plist), *OURS)
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertTrue(self.plist.read_bytes().startswith(b'bplist00'))
        self.assertEqual(self.read()['Exclusions'], OURS)

    def test_preserves_mode_and_owner(self):
        self.plist.chmod(0o640)
        before = self.plist.stat()
        self.run_tool('--plist', str(self.plist), *OURS)
        after = self.plist.stat()
        self.assertEqual(stat.S_IMODE(after.st_mode), 0o640)
        self.assertEqual((after.st_uid, after.st_gid), (before.st_uid, before.st_gid))

    def test_missing_plist_warns_and_passes(self):
        self.plist.unlink()
        run = self.run_tool('--plist', str(self.plist), *OURS)
        self.assertEqual(run.returncode, 0)
        self.assertEqual(len(run.stderr.splitlines()), 1)
        self.assertIn('is missing', run.stderr)
        self.assertEqual(self.restarts(), [])

    def test_unwritable_plist_warns_and_passes(self):
        self.root.chmod(0o500)
        self.addCleanup(self.root.chmod, 0o700)
        run = self.run_tool('--plist', str(self.plist), *OURS)
        self.assertEqual(run.returncode, 0)
        self.assertEqual(len(run.stderr.splitlines()), 1)
        self.assertIn('cannot update', run.stderr)
        self.assertEqual(self.restarts(), [])

    def test_relative_path_is_refused(self):
        run = self.run_tool('--plist', str(self.plist), 'relative/path')
        self.assertEqual(run.returncode, 2)
        self.assertEqual(self.read()['Exclusions'], [])
        self.assertEqual(self.restarts(), [])


if __name__ == '__main__':
    unittest.main(verbosity=2)
