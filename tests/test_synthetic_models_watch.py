"""Drive synthetic-models-watch against fake Synthetic catalogs.

The helper's `curl` command is stubbed on `PATH`, so these tests feed it
fixture bodies and record what it was asked instead of making network calls.
"""

import copy
import importlib.machinery
import json
import os
import subprocess
import sys
import tempfile
import types
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parents[1] / "scripts/synthetic-models-watch"
URL = "https://api.synthetic.new/openai/v1/models"

FAKE_CURL = """#!{python}
import json, os, sys
log = os.environ['FAKE_LOG']
calls = json.load(open(log)) if os.path.exists(log) else []
calls.append({{'argv': sys.argv[1:], 'stdin': sys.stdin.read()}})
json.dump(calls, open(log, 'w'))
outcomes = json.loads(os.environ['FAKE_OUTCOMES'])
outcome = outcomes[min(len(calls), len(outcomes)) - 1]
if isinstance(outcome, int):
    sys.stderr.write('curl: (22) The requested URL returned error: 503\\n')
    sys.exit(outcome)
sys.stdout.write(outcome)
"""


def row(model_id, **extra):
    entry = {
        "provider": "synthetic",
        "id": model_id,
        "display_name": model_id.title(),
        "input_modalities": ["text", "image"],
        "output_modalities": ["text"],
        "context_length": 524288,
        "max_output_length": 65536,
        "reasoning_parameters": {"efforts": ["low", "high", "max"]},
        "pricing": {
            "prompt": "$0.0000006",
            "completion": "$0.0000012",
            "image": "0",
            "request": "0",
            "input_cache_reads": "$0.00000003",
            "input_cache_writes": "0",
        },
        "supported_features": ["tools"],
    }
    entry.update(extra)
    return entry


def catalog(*rows):
    return {"data": list(rows)}


def many(count):
    return catalog(*[row(f"hf:org/model-{i:02d}") for i in range(count)])


class SyntheticWatchTestCase(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        root = Path(self.tmp.name)
        self.bin_dir = root / "bin"
        self.bin_dir.mkdir()
        curl = self.bin_dir / "curl"
        curl.write_text(FAKE_CURL.format(python=sys.executable))
        curl.chmod(0o755)
        self.log = root / "curl.json"
        self.snapshot = root / "synthetic-catalog.json"

    def run_watch(self, outcomes=None, extra=None):
        env = dict(os.environ)
        env["PATH"] = f"{self.bin_dir}:{env.get('PATH', '')}"
        env["FAKE_LOG"] = str(self.log)
        env["FAKE_OUTCOMES"] = json.dumps(outcomes or [])
        env["SYNTHETIC_API_KEY"] = "FAKE-CANARY key"
        args = [sys.executable, str(SCRIPT), "--retry-wait", "0"] + (extra or [])
        return subprocess.run(args, capture_output=True, text=True, env=env)

    def snapshot_of(self, body):
        proc = self.run_watch([json.dumps(body)], ["--snapshot", str(self.snapshot)])
        self.assertEqual(proc.returncode, 0, proc.stderr)
        return json.loads(self.snapshot.read_text())

    def test_keeps_the_fields_the_render_reads_with_prices_per_million(self):
        data = self.snapshot_of(catalog(row("hf:org/alpha")))["data"]
        self.assertEqual(
            data,
            [
                {
                    "id": "hf:org/alpha",
                    "name": "Hf:Org/Alpha",
                    "input": ["text", "image"],
                    "contextLength": 524288,
                    "maxOutput": 65536,
                    "cost": {"input": 0.6, "output": 1.2, "cacheRead": 0.03, "cacheWrite": 0},
                    "efforts": ["low", "high", "max"],
                }
            ],
        )

    def test_aliases_stay_in_the_snapshot(self):
        data = self.snapshot_of(catalog(row("hf:org/alpha"), row("syn:large:text", alias_of="Alpha")))["data"]
        self.assertEqual([m["id"] for m in data], ["hf:org/alpha", "syn:large:text"])

    def test_missing_cache_prices_cost_nothing(self):
        entry = row("hf:org/nocache")
        del entry["pricing"]["input_cache_reads"]
        del entry["pricing"]["input_cache_writes"]
        cost = self.snapshot_of(catalog(entry))["data"][0]["cost"]
        self.assertEqual(cost, {"input": 0.6, "output": 1.2, "cacheRead": 0, "cacheWrite": 0})

    def test_a_row_without_efforts_keeps_none(self):
        entry = row("hf:org/plain")
        del entry["reasoning_parameters"]
        self.assertNotIn("efforts", self.snapshot_of(catalog(entry))["data"][0])

    def test_malformed_efforts_are_omitted_with_a_warning(self):
        for levels in (["low", 1], "low", [], [""]):
            with self.subTest(levels):
                entry = row("hf:org/reasoner", reasoning_parameters={"efforts": levels})
                proc = self.run_watch([json.dumps(catalog(entry))], ["--snapshot", str(self.snapshot)])
                self.assertEqual(proc.returncode, 0, proc.stderr)
                self.assertIn("malformed efforts", proc.stderr)
                self.assertNotIn("efforts", json.loads(self.snapshot.read_text())["data"][0])
                self.snapshot.unlink()

    def test_rows_are_sorted_by_id(self):
        data = self.snapshot_of(catalog(row("syn:a"), row("hf:z"), row("hf:a")))["data"]
        self.assertEqual([m["id"] for m in data], ["hf:a", "hf:z", "syn:a"])

    def test_fetches_the_catalog_url_without_a_key(self):
        proc = self.run_watch([json.dumps(catalog(row("hf:org/alpha")))])
        self.assertEqual(proc.returncode, 0, proc.stderr)
        calls = json.loads(self.log.read_text())
        self.assertEqual(len(calls), 1)
        self.assertEqual(calls[0]["argv"][-1], URL)
        self.assertNotIn("-H", calls[0]["argv"])
        self.assertEqual(calls[0]["stdin"], "")
        self.assertNotIn("FAKE-CANARY", json.dumps(calls))

    def test_a_snapshot_below_the_retention_floor_leaves_the_file_alone(self):
        self.snapshot_of(many(10))
        before = self.snapshot.read_bytes()
        proc = self.run_watch([json.dumps(many(7))], ["--snapshot", str(self.snapshot)])
        self.assertEqual(proc.returncode, 1)
        self.assertIn("shrank from 10 to 7", proc.stderr)
        self.assertEqual(self.snapshot.read_bytes(), before)

    def test_an_unchanged_catalog_does_not_touch_the_file(self):
        self.snapshot_of(many(3))
        os.utime(self.snapshot, (1, 1))
        self.snapshot_of(many(3))
        self.assertEqual(self.snapshot.stat().st_mtime, 1)

    def test_a_malformed_row_is_skipped_and_its_previous_entry_survives(self):
        self.snapshot_of(catalog(row("hf:a"), row("hf:b")))
        broken = row("hf:b")
        del broken["context_length"]
        proc = self.run_watch([json.dumps(catalog(row("hf:a"), broken, row("hf:c")))], ["--snapshot", str(self.snapshot)])
        self.assertEqual(proc.returncode, 0, proc.stderr)
        self.assertIn("skipping catalog entry hf:b", proc.stderr)
        data = {m["id"]: m for m in json.loads(self.snapshot.read_text())["data"]}
        self.assertEqual(sorted(data), ["hf:a", "hf:b", "hf:c"])
        self.assertEqual(data["hf:b"]["contextLength"], 524288)

    def test_each_malformed_shape_is_skipped(self):
        def mutate(change):
            entry = copy.deepcopy(row("hf:bad"))
            change(entry)
            return entry

        shapes = {
            "no name": lambda e: e.pop("display_name"),
            "no text input": lambda e: e.update({"input_modalities": ["image"]}),
            "string context": lambda e: e.update({"context_length": "big"}),
            "zero output": lambda e: e.update({"max_output_length": 0}),
            "no pricing": lambda e: e.pop("pricing"),
            "no prompt price": lambda e: e["pricing"].pop("prompt"),
            "numeric price": lambda e: e["pricing"].update({"completion": 0.1}),
            "unparsable price": lambda e: e["pricing"].update({"completion": "$cheap"}),
            "negative price": lambda e: e["pricing"].update({"prompt": "-$1"}),
        }
        for label, change in shapes.items():
            with self.subTest(label):
                proc = self.run_watch([json.dumps(catalog(row("hf:good"), mutate(change)))], ["--snapshot", str(self.snapshot)])
                self.assertEqual(proc.returncode, 0, proc.stderr)
                self.assertIn("skipping catalog entry hf:bad", proc.stderr)
                self.assertEqual([m["id"] for m in json.loads(self.snapshot.read_text())["data"]], ["hf:good"])
                self.snapshot.unlink()

    def test_a_catalog_with_no_well_formed_row_is_refused(self):
        proc = self.run_watch([json.dumps(catalog({"id": "x"}))], ["--snapshot", str(self.snapshot)])
        self.assertEqual(proc.returncode, 1)
        self.assertIn("no well-formed models", proc.stderr)
        self.assertFalse(self.snapshot.exists())

    def test_one_failed_fetch_is_retried_and_two_leave_the_snapshot(self):
        proc = self.run_watch([22, json.dumps(catalog(row("hf:a")))], ["--snapshot", str(self.snapshot)])
        self.assertEqual(proc.returncode, 0, proc.stderr)
        self.assertEqual(len(json.loads(self.log.read_text())), 2)

        before = self.snapshot.read_bytes()
        self.log.unlink()
        proc = self.run_watch([22, "not json"], ["--snapshot", str(self.snapshot)])
        self.assertEqual(proc.returncode, 1)
        self.assertIn("failed twice", proc.stderr)
        self.assertEqual(self.snapshot.read_bytes(), before)


class CommittedSnapshotTestCase(unittest.TestCase):
    def test_every_committed_row_is_what_the_validator_accepts(self):
        loader = importlib.machinery.SourceFileLoader("synthetic_models_watch", str(SCRIPT))
        watch = types.ModuleType(loader.name)
        watch.__file__ = str(SCRIPT)
        loader.exec_module(watch)
        path = Path(__file__).resolve().parents[1] / "home/h82/agents/synthetic-catalog.json"
        rows = json.loads(path.read_text())["data"]
        self.assertTrue(rows)
        self.assertEqual([r["id"] for r in rows], sorted(r["id"] for r in rows))
        self.assertEqual([watch.previous_row(r) for r in rows], rows)


if __name__ == "__main__":
    unittest.main()
