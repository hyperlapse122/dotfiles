import importlib.machinery
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest

SCRIPT = Path(__file__).resolve().parents[1] / 'scripts/publish-cli-auth'
loader = importlib.machinery.SourceFileLoader('publisher', str(SCRIPT))
spec = importlib.util.spec_from_loader(loader.name, loader)
publisher = importlib.util.module_from_spec(spec)
loader.exec_module(publisher)
publisher.NPM_REGISTRIES = SCRIPT.parents[1] / 'modules/shared/npm-registries.json'
MANAGED = (b'//npm.pkg.github.com/:_authToken=FAKE_github_package\n'
           b'//gitlab.com/api/v4/:_authToken=FAKE_gitlab_package\n'
           b'//git.jpi.app/api/v4/:_authToken=FAKE_jpi_package\n')


class PublishTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.home = Path(self.tmp.name) / 'home'
        self.source = Path(self.tmp.name) / 'secrets'
        self.home.mkdir()
        self.source.mkdir()
        for name in ['github', 'gitlab', 'jpi']:
            for use in ['', '_package']:
                (self.source / f'{name}{use}_token').write_text(f'FAKE_{name}{use}')
        self.npmrc = self.home / '.npmrc'

    def publish(self):
        publisher.publish(self.source, self.home, 'octocat', 'gitlab-user', 'work-user')

    def test_writable_host_specific_configs_and_repair(self):
        self.publish()
        gh = self.home / '.config/gh/hosts.yml'
        glab = self.home / '.config/glab-cli/config.yml'
        data = json.loads(gh.read_text())['github.com']
        self.assertEqual(data['users']['octocat']['oauth_token'], 'FAKE_github')
        self.assertEqual(gh.stat().st_mode & 0o777, 0o600)
        self.assertFalse(gh.is_symlink())
        hosts = json.loads(glab.read_text())['hosts']
        self.assertEqual(hosts['gitlab.com']['token'], 'FAKE_gitlab')
        self.assertEqual(hosts['git.jpi.app']['token'], 'FAKE_jpi')
        inode = gh.stat().st_ino
        self.publish()
        self.assertEqual(inode, gh.stat().st_ino)
        gh.unlink()
        self.publish()
        self.assertTrue(gh.exists())

    def test_invalid_input_preserves_last_good_files(self):
        self.publish()
        gh = self.home / '.config/gh/hosts.yml'
        before = gh.read_bytes()
        (self.source / 'jpi_token').write_text('bad\nTOKEN')
        with self.assertRaises(ValueError):
            self.publish()
        self.assertEqual(before, gh.read_bytes())

    def test_npmrc_merge_replaces_only_managed_tokens(self):
        self.npmrc.write_bytes(
            b'@team:registry=https://gitlab.com/api/v4/groups/1/-/packages/npm/\n'
            b'//npm.pkg.github.com/:_authToken=stale\n'
            b'  //gitlab.com/api/v4/projects/7/packages/npm/:_authToken = stale\r\n'
            b'"//git.jpi.app/:_authToken" = stale\n'
            b'//git.jpi.app/api/v4/:always-auth=true\n'
            b'//gitlab.com.example/:_authToken=other\n'
            b'//registry.npmjs.org/:_authToken=other\r\n'
            b'; caf\xe9 //gitlab.com/:_authToken=comment\n'
            b'fund=false')
        self.npmrc.chmod(0o644)
        self.publish()
        self.assertEqual(
            self.npmrc.read_bytes(),
            MANAGED
            + b'@team:registry=https://gitlab.com/api/v4/groups/1/-/packages/npm/\n'
            b'//git.jpi.app/api/v4/:always-auth=true\n'
            b'//gitlab.com.example/:_authToken=other\n'
            b'//registry.npmjs.org/:_authToken=other\r\n'
            b'; caf\xe9 //gitlab.com/:_authToken=comment\n'
            b'fund=false')
        self.assertEqual(self.npmrc.stat().st_mode & 0o777, 0o600)
        inode = self.npmrc.stat().st_ino
        self.publish()
        self.assertEqual(inode, self.npmrc.stat().st_ino)

    def test_symlinked_npmrc_becomes_a_regular_file(self):
        target = Path(self.tmp.name) / 'shared-npmrc'
        target.write_bytes(b'fund=false\n')
        self.npmrc.symlink_to(target)
        self.publish()
        self.assertFalse(self.npmrc.is_symlink())
        self.assertEqual(self.npmrc.read_bytes(), MANAGED + b'fund=false\n')
        self.assertEqual(target.read_bytes(), b'fund=false\n')

    def test_npmrc_failure_publishes_nothing(self):
        utf16 = 'fund=false\n'.encode('utf-16')
        for token, npmrc in [('FAKE;cut', b'fund=false\n'), ('FAKE_jpi_package', utf16)]:
            with self.subTest(token=token):
                (self.source / 'jpi_package_token').write_text(token)
                self.npmrc.write_bytes(npmrc)
                with self.assertRaises(ValueError):
                    self.publish()
                self.assertEqual(list(self.home.iterdir()), [self.npmrc])
                self.assertEqual(self.npmrc.read_bytes(), npmrc)

    def test_symlink_directory_rejected(self):
        outside = Path(self.tmp.name) / 'outside'
        outside.mkdir()
        (self.home / '.config').symlink_to(outside, target_is_directory=True)
        with self.assertRaises(ValueError):
            self.publish()
        self.assertEqual(list(outside.iterdir()), [])


if __name__ == '__main__':
    unittest.main()
