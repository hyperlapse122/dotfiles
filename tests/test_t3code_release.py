"""Drive t3code-release against fake GitHub release-list fixtures.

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

SCRIPT = Path(__file__).resolve().parents[1] / "scripts/t3code-release"

LINUX_HEX = "ae074f49116a0312f14274bbed140e36e91fd1fb4d3ff68795970fe9c27333a9"
DARWIN_HEX = "83b4e65eb974471d5464f403319ec44b768eaa4943cdfd778e8c90b8c1cceaa9"
OTHER_HEX = "3af7561b69ce6c4b95376ad9899753d1055a433c76cfebc834dd07aa03a294c6"

DEFAULT_URL = "https://api.github.com/repos/pingdotgg/t3code/releases?per_page=50"

LINUX_ASSET = "T3-Code-x86_64.AppImage"


def darwin_asset(version):
    return f"T3-Code-{version}-arm64.zip"


def asset(name, hex_digest):
    return {"name": name, "digest": f"sha256:{hex_digest}"}


def release(tag, linux_digest=None, linux_count=1, darwin_count=1, prerelease=False, draft=False):
    """Build one release object shaped like GitHub's REST API response."""
    version = tag[1:] if tag.startswith("v") else tag
    assets = [
        asset("T3-Code-arm64.AppImage", OTHER_HEX),
        asset(f"T3-Code-{version}-amd64.deb", OTHER_HEX),
        asset(f"T3-Code-{version}-x64.zip", OTHER_HEX),
        asset(f"T3-Code-{version}-arm64.zip.blockmap", OTHER_HEX),
        asset(f"t3-{version}-linux-x64.tar.gz", OTHER_HEX),
        asset("SHA256SUMS", OTHER_HEX),
    ]
    for _ in range(darwin_count):
        assets.append(asset(darwin_asset(version), DARWIN_HEX))
    for _ in range(linux_count):
        entry = asset(LINUX_ASSET, LINUX_HEX)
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


class T3codeReleaseTestCase(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        root = Path(self.tmp.name)
        self.bin_dir = root / "bin"
        self.bin_dir.mkdir()
        curl = self.bin_dir / "curl"
        curl.write_text(FAKE_CURL.format(python=sys.executable))
        curl.chmod(0o755)
        self.output = root / "t3code-release.json"

    def run_release(self, body, extra_args=None, status=0):
        """Run against a release list; a nonzero status makes curl exit with it."""
        env = dict(os.environ)
        env["PATH"] = f"{self.bin_dir}:{env.get('PATH', '')}"
        env["FAKE_BODIES"] = json.dumps({DEFAULT_URL: status or body})
        args = [sys.executable, str(SCRIPT)]
        args.extend(extra_args if extra_args is not None else ["--dry-run"])
        return subprocess.run(args, capture_output=True, text=True, env=env)

    def write_pin(self, version):
        self.output.write_text(json.dumps({"version": version, "platforms": {}}))

    def assert_refused(self, result, needle):
        self.assertEqual(result.returncode, 1)
        self.assertIn("t3code-release:", result.stderr)
        self.assertIn(needle, result.stderr)

    def test_writes_version_and_each_asset_digest_when_newer(self):
        self.write_pin("0.1.14")
        result = self.run_release(releases(release("v0.1.15")), ["-o", str(self.output)])
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("updated", result.stdout)
        self.assertEqual(
            json.loads(self.output.read_text()),
            {
                "version": "0.1.15",
                "platforms": {
                    "x86_64-linux": {"asset": LINUX_ASSET, "sha256": LINUX_HEX, "hash": sri(LINUX_HEX)},
                    "aarch64-darwin": {
                        "asset": darwin_asset("0.1.15"),
                        "sha256": DARWIN_HEX,
                        "hash": sri(DARWIN_HEX),
                    },
                },
            },
        )

    def test_skips_nightly_and_preview_tags_and_picks_the_highest_version(self):
        body = releases(
            release("v0.2.0-nightly.20261201"),
            release("v0.2.0-preview.3"),
            release("v0.1.9"),
            release("v0.1.15"),
            release("v0.1.14"),
        )
        result = self.run_release(body)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(result.stdout)["version"], "0.1.15")

    def test_skips_a_prerelease_and_a_draft(self):
        body = releases(
            release("v0.2.0", prerelease=True),
            release("v0.1.16", draft=True),
            release("v0.1.15"),
        )
        result = self.run_release(body)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(result.stdout)["version"], "0.1.15")

    def test_refuses_when_no_stable_release_is_listed(self):
        result = self.run_release(releases(release("v0.2.0-nightly.20261201")))
        self.assert_refused(result, "no stable vX.Y.Z release")

    def test_a_corrupt_pin_file_is_replaced_by_the_resolved_release(self):
        self.output.write_text("not json")
        result = self.run_release(releases(release("v0.1.15")), ["-o", str(self.output)])
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(self.output.read_text())["version"], "0.1.15")

    def test_equal_or_older_version_leaves_the_pin_untouched(self):
        for pinned in ("0.1.15", "0.2.0"):
            with self.subTest(pinned=pinned):
                self.write_pin(pinned)
                before = self.output.read_bytes()
                result = self.run_release(releases(release("v0.1.15")), ["-o", str(self.output)])
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertIn("already up to date", result.stdout)
                self.assertEqual(self.output.read_bytes(), before)

    def test_missing_mac_zip_refuses_and_keeps_the_previous_pin(self):
        self.write_pin("0.1.14")
        before = self.output.read_bytes()
        result = self.run_release(releases(release("v0.1.15", darwin_count=0)), ["-o", str(self.output)])
        self.assert_refused(result, darwin_asset("0.1.15"))
        self.assertEqual(self.output.read_bytes(), before)

    def test_missing_digest_refuses_and_keeps_the_previous_pin(self):
        self.write_pin("0.1.14")
        before = self.output.read_bytes()
        body = release("v0.1.15")
        del body["assets"][-1]["digest"]
        result = self.run_release(releases(body), ["-o", str(self.output)])
        self.assert_refused(result, "invalid sha256 digest")
        self.assertEqual(self.output.read_bytes(), before)

    def test_duplicate_asset_refuses(self):
        result = self.run_release(releases(release("v0.1.15", linux_count=2)))
        self.assert_refused(result, LINUX_ASSET)

    def test_invalid_digest_refuses(self):
        result = self.run_release(releases(release("v0.1.15", linux_digest="sha1:abc")))
        self.assert_refused(result, "invalid sha256 digest")

    def test_curl_failure_and_non_json_refuse(self):
        self.assert_refused(self.run_release("", status=22), "failed")
        self.assert_refused(self.run_release("not json"), "not JSON")


if __name__ == "__main__":
    unittest.main()
