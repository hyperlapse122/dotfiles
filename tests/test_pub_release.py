"""Drive pub-release against a fake registry served from file:// URLs and a stub dart."""

import base64
import hashlib
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parents[1] / "scripts/pub-release"


def locked(url="https://pub.dev", source="hosted", sha256="a" * 64):
    return {
        "packages": {
            "args": {
                "dependency": "direct main",
                "description": {"name": "args", "sha256": sha256, "url": url},
                "source": source,
                "version": "2.7.0",
            }
        },
        "sdks": {"dart": ">=3.12.0 <4.0.0"},
    }


class PubRelease(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.tmp = Path(directory.name)
        self.pin = self.tmp / "pin.json"
        self.lock = self.tmp / "pubspec.lock.json"
        self.stub_dart(locked())

    def stub_dart(self, lock, status=0):
        """A dart that records the pubspec it was given and writes `lock`."""
        (self.tmp / "resolved.json").write_text(json.dumps(lock))
        dart = self.tmp / "bin/dart"
        dart.parent.mkdir(exist_ok=True)
        dart.write_text(
            f"#!/bin/sh\n[ \"$*\" = 'pub get' ] || exit 64\ncp pubspec.yaml {self.tmp}/seen.json\n"
            f"cp {self.tmp}/resolved.json pubspec.lock\necho 'dart says no' >&2\nexit {status}\n"
        )
        dart.chmod(0o755)

    def publish(self, version="1.3.0", checksum=None, **latest):
        archive = f"archive of {version}".encode()
        path = self.tmp / f"api/archives/demo-{version}.tar.gz"
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(archive)
        discontinued = latest.pop("isDiscontinued", False)
        record = {
            "name": "demo",
            "isDiscontinued": discontinued,
            "latest": {
                "version": version,
                "archive_sha256": checksum or hashlib.sha256(archive).hexdigest(),
                "pubspec": {
                    "name": "demo",
                    "dependencies": {"args": "^2.7.0"},
                    "dev_dependencies": {"test": "any"},
                },
                **latest,
            },
        }
        api = self.tmp / "api/packages/demo"
        api.parent.mkdir(parents=True, exist_ok=True)
        api.write_text(json.dumps(record))
        return archive

    def run_script(self):
        return subprocess.run(
            [sys.executable, str(SCRIPT), "--package", "demo", "--output", str(self.pin),
             "--lock", str(self.lock), "--registry-url", f"file://{self.tmp}"],
            env={**os.environ, "PATH": f"{self.tmp}/bin:{os.environ['PATH']}"},
            capture_output=True, text=True,
        )

    def test_writes_pin_and_lock(self):
        archive = self.publish()
        self.pin.write_text(json.dumps({"version": "1.2.9", "hash": "x"}))
        result = self.run_script()
        self.assertEqual(result.returncode, 0, result.stderr)
        digest = base64.b64encode(hashlib.sha256(archive).digest()).decode()
        self.assertEqual(json.loads(self.pin.read_text()), {"version": "1.3.0", "hash": f"sha256-{digest}"})
        self.assertEqual(json.loads(self.lock.read_text()), locked())

    def test_locks_only_runtime_dependencies(self):
        self.publish()
        self.assertEqual(self.run_script().returncode, 0)
        seen = json.loads((self.tmp / "seen.json").read_text())
        self.assertEqual(seen, {"name": "demo", "dependencies": {"args": "^2.7.0"}})

    def test_keeps_a_pin_that_is_not_older(self):
        for current in ("1.3.0", "1.10.0"):
            with self.subTest(current=current):
                self.publish()
                pinned = json.dumps({"version": current, "hash": "x"})
                self.pin.write_text(pinned)
                result = self.run_script()
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(self.pin.read_text(), pinned)
                self.assertFalse(self.lock.exists())

    def assert_refused(self, message):
        result = self.run_script()
        self.assertEqual(result.returncode, 1)
        self.assertIn(message, result.stderr)
        self.assertFalse(self.pin.exists())
        self.assertFalse(self.lock.exists())

    def test_refuses_checksum_mismatch(self):
        self.publish(checksum="0" * 64)
        self.assert_refused("the registry lists")

    def test_refuses_retracted_version(self):
        self.publish(retracted=True)
        self.assert_refused("is retracted")

    def test_refuses_discontinued_package(self):
        self.publish(isDiscontinued=True)
        self.assert_refused("is discontinued")

    def test_refuses_prerelease_version(self):
        self.publish(version="1.3.0-beta")
        self.assert_refused("not a plain version string")

    def test_reports_a_failed_resolution(self):
        self.publish()
        self.stub_dart(locked(), status=65)
        self.assert_refused("dart says no")

    def test_refuses_foreign_dependencies(self):
        self.publish()
        for lock in (locked(url="https://example.com"), locked(source="git")):
            with self.subTest(lock=lock):
                self.stub_dart(lock)
                self.assert_refused("comes from outside https://pub.dev")

    def test_refuses_dependency_without_checksum(self):
        self.publish()
        self.stub_dart(locked(sha256=""))
        self.assert_refused("has no sha256 checksum")


if __name__ == "__main__":
    unittest.main()
