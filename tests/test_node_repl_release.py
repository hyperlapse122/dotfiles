"""Drive node-repl-release with stubbed Debian and Homebrew requests."""

import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path


SCRIPT = Path(__file__).resolve().parents[1] / "scripts/node-repl-release"
APP_ROOT = "https://persistent.oaistatic.com/codex-app-prod"
LINUX_INDEX = f"{APP_ROOT}/linux/deb/dists/stable/main/binary-amd64/Packages"
DARWIN_CASK = "https://formulae.brew.sh/api/cask/chatgpt.json"

EXPECTED = {
    "x86_64-linux": {
        "version": "2.10.0",
        "hash": "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=",
    },
    "aarch64-darwin": {
        "version": "3.1.4",
        "hash": "sha256-//////////////////////////////////////////8=",
    },
}


def stanza(version, arch="amd64"):
    return (
        f"Package: chatgpt\nVersion: {version}\nArchitecture: {arch}\n"
        f"Filename: pool/main/c/chatgpt/chatgpt_{version}_{arch}.deb\n"
        f"SHA256: {'00' * 32}\n"
    )


PACKAGES = "\n".join([stanza("2.10.0"), stanza("2.9.0"), stanza("9.0", "arm64")])
CASK = {
    "version": "3.1.4",
    "url": f"{APP_ROOT}/ChatGPT-darwin-arm64-3.1.4.zip",
    "sha256": "FF" * 32,
}


class NodeReplReleaseTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.output = self.root / "node-repl-release.json"
        curl = self.root / "curl"
        curl.write_text(
            f"#!{sys.executable}\n"
            "import json, os, sys\n"
            "body = json.loads(os.environ['RELEASE_FIXTURES'])[sys.argv[-1]]\n"
            "if body is None:\n"
            "    sys.exit(22)\n"
            "sys.stdout.write(body)\n",
            encoding="utf-8",
        )
        curl.chmod(0o755)

    def run_release(self, *args, linux=PACKAGES, darwin=json.dumps(CASK)):
        env = {
            **os.environ,
            "PATH": f"{self.root}:{os.environ.get('PATH', '')}",
            "RELEASE_FIXTURES": json.dumps({LINUX_INDEX: linux, DARWIN_CASK: darwin}),
        }
        return subprocess.run(
            [sys.executable, str(SCRIPT), *map(str, args)],
            env=env,
            capture_output=True,
            text=True,
            check=False,
        )

    def test_dry_run_resolves_platform_versions_independently(self):
        result = self.run_release("--dry-run", "--output", self.output)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(result.stdout), EXPECTED)
        self.assertFalse(self.output.exists())

    def test_writes_output_and_preserves_identical_pins(self):
        result = self.run_release("--output", self.output)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(self.output.read_text()), EXPECTED)

        original = json.dumps(EXPECTED)
        self.output.write_text(original)
        result = self.run_release("--output", self.output)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.output.read_text(), original)

    def test_keeps_newer_pin_while_updating_other_platform(self):
        current = {
            "x86_64-linux": {**EXPECTED["x86_64-linux"], "version": "2.11.0"},
            "aarch64-darwin": {**EXPECTED["aarch64-darwin"], "version": "3.1.3"},
        }
        self.output.write_text(json.dumps(current))
        result = self.run_release("--output", self.output)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(
            json.loads(self.output.read_text()),
            {**EXPECTED, "x86_64-linux": current["x86_64-linux"]},
        )

    def test_rejects_invalid_upstream_data_without_writing(self):
        original = json.dumps(
            {**EXPECTED, "x86_64-linux": {**EXPECTED["x86_64-linux"], "version": "2.9.0"}}
        )
        self.output.write_text(original)
        scenarios = {
            "wrong Debian filename": {
                "linux": PACKAGES.replace("chatgpt_2.10.0_amd64.deb", "chatgpt_2.9.0_amd64.deb"),
            },
            "invalid Debian hash": {"linux": PACKAGES.replace("00" * 32, "bad", 1)},
            "no stable Debian version": {"linux": stanza("2.11.0-beta")},
            "wrong cask host": {
                "darwin": json.dumps({**CASK, "url": CASK["url"].replace(APP_ROOT, "https://other.example")}),
            },
            "wrong cask architecture": {
                "darwin": json.dumps({**CASK, "url": CASK["url"].replace("arm64", "x64")}),
            },
            "invalid cask version": {"darwin": json.dumps({**CASK, "version": "3.1.4-beta"})},
            "invalid cask hash": {"darwin": json.dumps({**CASK, "sha256": "no_check"})},
            "invalid cask JSON": {"darwin": "{"},
            "failed cask fetch": {"darwin": None},
        }
        for name, fixtures in scenarios.items():
            with self.subTest(name=name):
                result = self.run_release("--output", self.output, **fixtures)
                self.assertEqual(result.returncode, 1, result.stderr)
                self.assertEqual(self.output.read_text(), original)


if __name__ == "__main__":
    unittest.main()
