#!/usr/bin/env python3
"""Exercise the public CLI with synthetic inputs in a disposable directory."""
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
MODELS = ("t9", "t10", "a10", "linkzone2", "tmohs1", "turbo2")


class Reports(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.db = self.root / "hardware" / "devices.json"
        self.script = self.root / "tools" / "hardware.py"
        for path in (self.script, self.db):
            path.parent.mkdir()
            shutil.copyfile(ROOT / path.relative_to(self.root), path)
        profile = json.loads(self.db.read_text(encoding="utf-8"))
        self.assertEqual(set(profile["profiles"]), set(MODELS))
        profile["reports"] = []
        self.db.write_text(json.dumps(profile))
        self.input = self.root / "report.json"
        self.args = ["record", "--physical", "--model", "t9", "--version", "v1.4.0",
                     "--firmware", "R717F21.FR.M2602", "--engine", "ss"]

    def cli(self, *args, ok=True):
        proc = subprocess.run([sys.executable, str(self.script), *args], cwd=self.root,
                              capture_output=True, encoding="utf-8")
        self.assertEqual(proc.returncode == 0, ok, proc.stderr or proc.stdout)
        self.assertNotIn("Traceback", proc.stderr)
        self.assertNotIn("PRIVATE", proc.stderr + proc.stdout)
        return proc.stdout

    def test_models(self):
        self.assertIn("0 physical reports", self.cli("check"))
        self.assertIn("没有匹配的真机记录", self.cli("summary", "--lang", "zh"))
        for model in MODELS:
            for engine in ("ss", "xray"):
                report = self.cli("record", "--physical", "--model", model, "--engine", engine,
                                  "--version", "v1.4.0", "--firmware", "SYNTHETIC01", "--revision", "03",
                                  "--software", "BUILD02", "--pass", "install", "tcp", "udp", "dns",
                                  "--fail", "lte", "--download-mbps", "24.5")
                self.input.write_text(report)
                self.cli("add", "report.json")
        self.assertIn("12 physical reports", self.cli("check"))
        output = self.cli("summary")
        for model in MODELS:
            self.assertIn("| " + model + " |", output)
        self.assertEqual(output.count(" | 1 | 1 |"), 6)
        filtered = self.cli("summary", "--model", "a10", "--firmware", "SYNTHETIC01")
        self.assertEqual(filtered.count("BUILD02"), 2)
        self.assertIn("install, tcp, udp, dns | lte | — | 24.5", filtered)
        self.assertNotIn("t10", filtered)
        self.assertIn("No matching physical reports", self.cli("summary", "--firmware", "OTHER"))

    def test_layout(self):
        (self.root / "sample.txt").write_text("ram_total_KiB=120000\nram_available_KiB=41000\n"
                                             "data_free_KiB=unknown\nrun_free_KiB=33PRIVATE\n"
                                             "ss_peak_KiB=6543\nxray_peak_KiB=12345\nother=PRIVATE\n")
        extra = ["--layout", "sample.txt"]
        run = json.loads(self.cli(*self.args, *extra, "--pass", "install"))
        self.assertEqual(run["ram_total_KiB"], 120000)
        self.assertEqual(run["ram_available_KiB"], 41000)
        self.assertEqual(run["peak_KiB"], 6543)
        self.assertIsNone(run["data_free_KiB"])
        self.assertIsNone(run["run_free_KiB"])
        self.assertNotIn("other", run)
        xray = self.args[:-1] + ["xray"]
        self.assertEqual(json.loads(self.cli(*xray, *extra, "--pass", "install"))["peak_KiB"], 12345)
        self.assertEqual(json.loads(self.cli(*xray, *extra, "--pass", "install", "--peak-kib", "7654"))["peak_KiB"], 7654)
        failed = json.loads(self.cli(*self.args, *extra, "--fail", "install"))
        self.assertIsNone(failed["peak_KiB"])
        self.assertEqual(failed["tests"], {"install": "fail"})

    def test_reject(self):
        self.cli("record", *self.args[2:], "--pass", "install", ok=False)
        self.cli(*self.args, "--fail", "install", "--pass", "install", ok=False)
        self.cli(*self.args, "--pass", "install", "PRIVATE", ok=False)
        self.cli(*self.args, "--pass", "install", "tcp", "--download-mbps", "nan", ok=False)
        run = json.loads(self.cli(*self.args, "--pass", "install"))
        original = self.db.read_bytes()
        for bad in ({"name": "PRIVATE"}, {"firmware": "123456789012345"}, {"firmware": "192.168.0.1"},
                    {"revision": "aa-bb-cc-dd-ee-11"}, {"software": "https://PRIVATE"},
                    {"version": "v1.4.0 PRIVATE"}, {"physical": 1}, {"model": "other"}, {"engine": "other"},
                    {"tests": {"install": "pass", "PRIVATE": "pass"}}, {"tests": {"tcp": "pass"}},
                    {"tests": {"install": "fail", "tcp": "pass"}}, {"peak_KiB": -1},
                    {"ram_total_KiB": 50, "ram_available_KiB": 51}, {"peak_KiB": True}, {"download_Mbps": 10}):
            self.input.write_text(json.dumps(dict(run, **bad)))
            self.cli("add", "report.json", ok=False)
        self.input.write_text('{"model":"PRIVATE","model":"t9"}')
        self.cli("check", "report.json", ok=False)
        self.assertEqual(self.db.read_bytes(), original)
        self.input.write_text(json.dumps(run))
        self.cli("check", "report.json")
        self.assertEqual(self.db.read_bytes(), original)
        self.cli("add", "report.json")
        self.cli("add", "report.json", ok=False)
        self.assertIn("1 physical report.", self.cli("check"))

    def test_missing_profile(self):
        db = json.loads(self.db.read_text())
        del db["profiles"]["a10"]
        self.db.write_text(json.dumps(db))
        self.cli("check", ok=False)


if __name__ == "__main__":
    unittest.main()
