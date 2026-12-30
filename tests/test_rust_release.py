"""Drive rust-release against channel manifests served from file:// URLs."""

import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parents[1] / "scripts/rust-release"

LINUX = "x86_64-unknown-linux-gnu"
MACOS = "aarch64-apple-darwin"


def manifest(version="1.101.0 (4fe83d837 2026-12-22)", available=(LINUX, MACOS)):
    # cargo carries a version of its own, which must not reach the pin.
    lines = [
        'manifest-version = "2"',
        "[pkg.cargo]",
        'version = "0.102.0 (6b5fa4792 2026-12-16)"',
        "[pkg.rust]",
        f'version = "{version}"',
    ]
    for platform in (LINUX, MACOS):
        lines += [f"[pkg.rust.target.{platform}]", f"available = {str(platform in available).lower()}"]
    return "\n".join(lines) + "\n"


class RustReleaseTestCase(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.source = Path(tmp.name) / "channel.toml"
        self.output = Path(tmp.name) / "rust-release.json"

    def run_release(self, body, pinned=None):
        if body is not None:
            self.source.write_text(body)
        if pinned is not None:
            self.output.write_text(json.dumps({"version": pinned}))
        return subprocess.run(
            [sys.executable, str(SCRIPT), "--source-url", self.source.as_uri(), "--output", str(self.output)],
            capture_output=True,
            text=True,
        )

    def assert_pinned(self, version):
        self.assertEqual(json.loads(self.output.read_text()), {"version": version})

    def assert_refused(self, body, message):
        result = self.run_release(body, pinned="1.100.1")
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn(message, result.stderr)
        self.assert_pinned("1.100.1")

    def test_writes_a_pin_when_none_exists(self):
        result = self.run_release(manifest())
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assert_pinned("1.101.0")

    def test_compares_versions_as_numbers(self):
        result = self.run_release(manifest(), pinned="1.99.1")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assert_pinned("1.101.0")

    def test_keeps_a_pin_that_is_not_older(self):
        for pinned in ("1.101.0", "1.101.1"):
            with self.subTest(pinned=pinned):
                result = self.run_release(manifest(), pinned=pinned)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assert_pinned(pinned)

    def test_refuses_a_release_without_a_host_toolchain(self):
        self.assert_refused(manifest(available=(LINUX,)), MACOS)

    def test_refuses_a_prerelease(self):
        self.assert_refused(manifest(version="1.102.0-beta.1 (4fe83d837 2026-12-22)"), "plain version")

    def test_refuses_a_body_that_is_not_a_manifest(self):
        self.assert_refused("<html>", "not TOML")
        self.assert_refused("[pkg]\n", "no rust package")

    def test_reports_a_failed_download(self):
        self.assert_refused(None, "failed with status")


if __name__ == "__main__":
    unittest.main()
