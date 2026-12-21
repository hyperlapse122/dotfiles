import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parents[1] / "scripts/codex-release"
SOURCE = "https://api.github.com/repos/openai/codex/releases/latest"
LINUX = "codex-package-x86_64-unknown-linux-musl.tar.gz"
DARWIN = "codex-package-aarch64-apple-darwin.tar.gz"


def release(**fields):
    return {
        "tag_name": "rust-v0.10.0",
        "draft": False,
        "prerelease": False,
        "assets": [
            {"name": LINUX + ".sig"},
            {"name": LINUX, "digest": "sha256:" + "00" * 32},
            {"name": DARWIN, "digest": "sha256:" + "FF" * 32},
        ],
        **fields,
    }


class CodexReleaseTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        root = Path(tmp.name)
        self.output = root / "codex-release.json"
        self.env = dict(os.environ, PATH=f"{root}:{os.environ['PATH']}")
        curl = root / "curl"
        curl.write_text(
            f"#!{sys.executable}\n"
            "import os, sys\n"
            f"assert sys.argv[1:] == ['-sfL', '--max-time', '60', {SOURCE!r}]\n"
            "sys.stdout.write(os.environ['RELEASE_RESPONSE'])\n"
        )
        curl.chmod(0o755)

    def run_release(self, body, *args):
        return subprocess.run(
            [sys.executable, str(SCRIPT), *args],
            env=dict(self.env, RELEASE_RESPONSE=body),
            capture_output=True,
            text=True,
        )

    def test_writes_exact_assets_and_sri_when_newer(self):
        self.output.write_text('{"version":"0.9.9"}')
        result = self.run_release(json.dumps(release()), "--output", str(self.output))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(
            json.loads(self.output.read_text()),
            {
                "version": "0.10.0",
                "platforms": {
                    "x86_64-linux": {"asset": LINUX, "hash": "sha256-" + "A" * 43 + "="},
                    "aarch64-darwin": {"asset": DARWIN, "hash": "sha256-" + "/" * 42 + "8="},
                },
            },
        )

    def test_dry_run_leaves_output_unwritten(self):
        result = self.run_release(json.dumps(release()), "--dry-run", "--output", str(self.output))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(result.stdout)["version"], "0.10.0")
        self.assertFalse(self.output.exists())

    def test_leaves_equal_or_newer_pin_untouched(self):
        for version in ("0.10.0", "0.100.0", "1.0.0"):
            with self.subTest(version=version):
                before = json.dumps({"version": version})
                self.output.write_text(before)
                result = self.run_release(json.dumps(release()), "-o", str(self.output))
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(self.output.read_text(), before)

    def test_refuses_invalid_release_without_replacing_pin(self):
        assets = release()["assets"]
        cases = {
            "invalid JSON": "{",
            "invalid shape": "[]",
            "prerelease": json.dumps(release(prerelease=True)),
            "draft": json.dumps(release(draft=True)),
            "wrong tag": json.dumps(release(tag_name="v0.10.0")),
            "prerelease tag": json.dumps(release(tag_name="rust-v0.10.0-rc.1")),
            "missing asset": json.dumps(release(assets=assets[:-1])),
            "repeated asset": json.dumps(release(assets=assets + [assets[1]])),
            "missing digest": json.dumps(release(assets=assets[:-1] + [{"name": DARWIN}])),
            "invalid digest": json.dumps(
                release(assets=assets[:-1] + [{"name": DARWIN, "digest": "sha256:" + "00" * 32 + "\n"}])
            ),
        }
        before = '{"version":"0.9.9"}'
        self.output.write_text(before)
        for label, body in cases.items():
            with self.subTest(label=label):
                result = self.run_release(body, "--output", str(self.output))
                self.assertEqual(result.returncode, 1, result.stderr)
                self.assertIn("codex-release:", result.stderr)
                self.assertEqual(self.output.read_text(), before)


if __name__ == "__main__":
    unittest.main()
