"""Drive orca-release against fake GitHub release-list fixtures.

The helper's `curl` command is stubbed on `PATH` so these tests feed it fixture
bodies, keyed by URL, instead of network calls.
"""

import base64
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parents[1] / "scripts/orca-release"

LINUX_HEX = "27552e3a2852c7663b7b174713e36a8a60d29d225e5b2b253b4c3aad394dcc4b"
DARWIN_HEX = "40df16c1d704e17fde384ae211cf0451fcd4d54a4e9a4e48a8fe93bad20152dc"
OTHER_HEX = "9d10185acdb72336e086e699ca363a6065f410fd3c1caed0dc8046e95ac06ccb"

SKILL_HEX = "5c2e5d1fd6f08a0bbd77c4a3d2a2fa7c6f9b1e0e3a3e7b3f9f1c5b4b8f6a1d20"

DEFAULT_URL = "https://api.github.com/repos/stablyai/orca/releases?per_page=100"


def manifest_url(tag):
    return f"https://raw.githubusercontent.com/stablyai/orca/{tag}/resources/skills/current-manifest.json"


def manifest(*skills):
    """Build a bundled skill manifest; each skill is (name, files)."""
    return json.dumps({"schemaVersion": 3, "skills": [{"name": name, "files": files} for name, files in skills]})


def skill_md(digest=SKILL_HEX):
    return [{"path": "SKILL.md", "exactSha256": digest}]


ONE_SKILL = manifest(("orca-cli", skill_md()))


def linux_asset(version):
    return f"orca-ide_{version}_amd64.deb"


def darwin_asset(version):
    return f"Orca-{version}-arm64-mac.zip"


def asset(name, hex_digest):
    return {"name": name, "digest": f"sha256:{hex_digest}"}


def release(tag, linux_digest=None, linux_count=1, darwin_count=1, prerelease=False, draft=False):
    """Build one release object shaped like GitHub's REST API response."""
    version = tag[1:] if tag.startswith("v") else tag
    assets = [
        asset(f"Orca-{version}-mac.zip", OTHER_HEX),
        asset(f"orca-ide_{version}_arm64.deb", OTHER_HEX),
        asset("orca-linux.AppImage", OTHER_HEX),
        asset("orca-macos-arm64.dmg", OTHER_HEX),
        asset("latest-mac.yml", OTHER_HEX),
    ]
    for _ in range(darwin_count):
        assets.append(asset(darwin_asset(version), DARWIN_HEX))
    for _ in range(linux_count):
        entry = asset(linux_asset(version), LINUX_HEX)
        if linux_digest is not None:
            entry["digest"] = linux_digest
        assets.append(entry)
    return {"tag_name": tag, "prerelease": prerelease, "draft": draft, "assets": assets}


def releases(*items):
    return json.dumps(list(items))


def sri(hex_digest):
    return "sha256-" + base64.b64encode(bytes.fromhex(hex_digest)).decode("ascii")


FAKE_CURL = """#!{python}
import json, os, sys
bodies = json.loads(os.environ['FAKE_BODIES'])
if sys.argv[1:4] != ['-sfL', '--max-time', '60'] or len(sys.argv) != 5 or sys.argv[4] not in bodies:
    sys.stderr.write(f'unexpected curl argv: {{sys.argv[1:]!r}}\\n')
    sys.exit(99)
body = bodies[sys.argv[4]]
if isinstance(body, int):
    sys.exit(body)
sys.stdout.write(body)
"""


class OrcaReleaseTestCase(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        root = Path(self.tmp.name)
        self.bin_dir = root / "bin"
        self.bin_dir.mkdir()
        curl = self.bin_dir / "curl"
        curl.write_text(FAKE_CURL.format(python=sys.executable))
        curl.chmod(0o755)
        self.output = root / "orca-release.json"

    def run_release(self, body, extra_args=None, status=0, manifests=None):
        """Run against a release list and, by default, one skill manifest per listed tag.

        A body or manifest given as an int makes curl exit with that status.
        """
        bodies = {DEFAULT_URL: status or body}
        if manifests is None:
            try:
                manifests = {item["tag_name"]: ONE_SKILL for item in json.loads(body)}
            except (json.JSONDecodeError, TypeError):
                manifests = {}
        bodies.update({manifest_url(tag): value for tag, value in manifests.items()})
        env = dict(os.environ)
        env["PATH"] = f"{self.bin_dir}:{env.get('PATH', '')}"
        env["FAKE_BODIES"] = json.dumps(bodies)
        args = [sys.executable, str(SCRIPT)]
        args.extend(extra_args if extra_args is not None else ["--dry-run"])
        return subprocess.run(args, capture_output=True, text=True, env=env)

    def write_pin(self, version):
        self.output.write_text(json.dumps({"version": version, "platforms": {}}))

    def assert_refused(self, result, needle):
        self.assertEqual(result.returncode, 1)
        self.assertIn("orca-release:", result.stderr)
        self.assertIn(needle, result.stderr)

    def test_writes_version_and_each_asset_digest_when_newer(self):
        self.write_pin("1.4.285")
        result = self.run_release(releases(release("v1.4.286")), ["-o", str(self.output)])
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("updated", result.stdout)
        self.assertEqual(
            json.loads(self.output.read_text()),
            {
                "version": "1.4.286",
                "platforms": {
                    "x86_64-linux": {
                        "asset": linux_asset("1.4.286"),
                        "sha256": LINUX_HEX,
                        "hash": sri(LINUX_HEX),
                    },
                    "aarch64-darwin": {
                        "asset": darwin_asset("1.4.286"),
                        "sha256": DARWIN_HEX,
                        "hash": sri(DARWIN_HEX),
                    },
                },
                "skills": {"orca-cli": {"sha256": SKILL_HEX, "hash": sri(SKILL_HEX)}},
            },
        )

    def test_pins_every_skill_from_the_resolved_tag(self):
        body = manifest(("orca-cli", skill_md()), ("orchestration", skill_md(LINUX_HEX)))
        result = self.run_release(releases(release("v1.4.286")), manifests={"v1.4.286": body})
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(
            json.loads(result.stdout)["skills"],
            {
                "orca-cli": {"sha256": SKILL_HEX, "hash": sri(SKILL_HEX)},
                "orchestration": {"sha256": LINUX_HEX, "hash": sri(LINUX_HEX)},
            },
        )

    def test_a_skill_manifest_it_cannot_pin_refuses_and_keeps_the_previous_pin(self):
        cases = {
            "failed": 22,
            "not JSON": "not json",
            "lists no skills": manifest(),
            "other than one SKILL.md": manifest(("orca-cli", skill_md() + [{"path": "ref.md", "exactSha256": SKILL_HEX}])),
            "invalid sha256 digest": manifest(("orca-cli", skill_md("abc"))),
            "invalid or repeated skill name": manifest(("orca-cli", skill_md()), ("orca-cli", skill_md())),
        }
        for needle, body in cases.items():
            with self.subTest(needle=needle):
                self.write_pin("1.4.284")
                before = self.output.read_bytes()
                result = self.run_release(
                    releases(release("v1.4.285")), ["-o", str(self.output)], manifests={"v1.4.285": body}
                )
                self.assert_refused(result, needle)
                self.assertEqual(self.output.read_bytes(), before)

    def test_skips_android_tags_and_picks_the_highest_version(self):
        body = releases(
            release("android-v0.0.73"),
            release("v1.4.284"),
            release("v1.4.1000"),
            release("v1.4.285"),
        )
        result = self.run_release(body)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(result.stdout)["version"], "1.4.1000")

    def test_a_release_candidate_tag_is_never_resolved(self):
        body = releases(release("v1.5.0-rc.1"), release("v1.4.285"))
        result = self.run_release(body)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(result.stdout)["version"], "1.4.285")

    def test_skips_a_prerelease_and_a_draft(self):
        body = releases(
            release("v1.5.0", prerelease=True),
            release("v1.4.290", draft=True),
            release("v1.4.285"),
        )
        result = self.run_release(body)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(result.stdout)["version"], "1.4.285")

    def test_refuses_when_no_stable_release_is_listed(self):
        result = self.run_release(releases(release("android-v0.0.73")))
        self.assert_refused(result, "no stable vX.Y.Z release")

    def test_a_corrupt_pin_file_is_replaced_by_the_resolved_release(self):
        self.output.write_text("not json")
        result = self.run_release(releases(release("v1.4.285")), ["-o", str(self.output)])
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(self.output.read_text())["version"], "1.4.285")

    def test_equal_or_older_version_leaves_the_pin_untouched(self):
        for pinned in ("1.4.285", "1.5.0"):
            with self.subTest(pinned=pinned):
                self.write_pin(pinned)
                before = self.output.read_bytes()
                result = self.run_release(releases(release("v1.4.285")), ["-o", str(self.output)])
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertIn("already up to date", result.stdout)
                self.assertEqual(self.output.read_bytes(), before)

    def test_missing_mac_zip_refuses_and_keeps_the_previous_pin(self):
        self.write_pin("1.4.284")
        before = self.output.read_bytes()
        result = self.run_release(releases(release("v1.4.285", darwin_count=0)), ["-o", str(self.output)])
        self.assertEqual(result.returncode, 1)
        self.assertIn(darwin_asset("1.4.285"), result.stderr)
        self.assertEqual(self.output.read_bytes(), before)

    def test_missing_digest_refuses_and_keeps_the_previous_pin(self):
        self.write_pin("1.4.284")
        before = self.output.read_bytes()
        body = release("v1.4.285")
        del body["assets"][-1]["digest"]
        result = self.run_release(releases(body), ["-o", str(self.output)])
        self.assert_refused(result, "invalid sha256 digest")
        self.assertEqual(self.output.read_bytes(), before)

    def test_duplicate_asset_refuses(self):
        result = self.run_release(releases(release("v1.4.285", linux_count=2)))
        self.assert_refused(result, linux_asset("1.4.285"))

    def test_invalid_digest_refuses(self):
        result = self.run_release(releases(release("v1.4.285", linux_digest="sha1:abc")))
        self.assert_refused(result, "invalid sha256 digest")

    def test_curl_failure_and_non_json_refuse(self):
        self.assert_refused(self.run_release("", status=22), "failed")
        self.assert_refused(self.run_release("not json"), "not JSON")


if __name__ == "__main__":
    unittest.main()
