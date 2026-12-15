"""Tests of goodlinks_run_evidence.py (GH41-AC25)."""

import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).with_name("goodlinks_run_evidence.py")

FINGERPRINT = {"links": 142025, "linksSha256": "a" * 64, "highlights": 0, "highlightsSha256": "b" * 64}
DRY = {
    "source": "goodlinks", "dryRun": True, "end": "finished", "resumed": False, "pages": 143,
    "read": 142025, "toSend": 141970, "skipped": {"notHttp": 55, "invalid": 0},
    "suspectDates": 0, "duplicateUrls": 12, "highlights": 0, "attributesBytes": 92000000,
    "retries": {"goodlinks": 0, "server": 0}, "serverCalls": 0,
    "warnings": ["The order of the links saved at 2012-03-04T05:06:07Z changed"],
    "skippedIds": [{"id": "SECRET-ID", "reason": "not-http"}],
}
RUN = dict(DRY, dryRun=False, new=141950, alreadyStored=20,
           skipped={"notHttp": 55, "invalid": 0, "refused": 0},
           attributes={"namespace": "goodlinks", "updated": 141970, "unchanged": 0, "notFound": 0, "skipped": 0})
RUN.pop("toSend")
REPEAT = dict(RUN, new=0, alreadyStored=141970,
              attributes={"namespace": "goodlinks", "updated": 0, "unchanged": 141970, "notFound": 0, "skipped": 0})
PRODUCTION = {"liveLinks": 141990, "goodlinksNamespace": 141970}


class EvidenceTest(unittest.TestCase):
    def setUp(self):
        self.dir = Path(tempfile.mkdtemp())

    def write(self, name, value):
        path = self.dir / name
        path.write_text(json.dumps(value))
        return str(path)

    def run_script(self, after=FINGERPRINT, repeat=REPEAT):
        args = [
            sys.executable, str(SCRIPT),
            "--before", self.write("before.json", FINGERPRINT),
            "--dry-run", self.write("dry.json", DRY),
            "--run", self.write("run.json", RUN),
            "--after", self.write("after.json", after),
            "--repeat", self.write("repeat.json", repeat),
            "--production", self.write("production.json", PRODUCTION),
        ]
        return subprocess.run(args, capture_output=True, text=True, check=False)

    def test_GH41_AC25_writes_counts_only_and_passes(self):
        done = self.run_script()
        self.assertEqual(done.returncode, 0, done.stderr)
        out = done.stdout
        self.assertIn("| GoodLinks links (before) | 142025 |", out)
        self.assertIn("| Fingerprints equal | yes |", out)
        self.assertIn("| Second run: namespace values unchanged | 141970 |", out)
        self.assertIn("| Run: warnings | 1 |", out)
        for secret in ("SECRET-ID", "2012-03-04", "http"):
            self.assertNotIn(secret, out)

    def test_GH41_AC25_a_changed_fingerprint_fails(self):
        done = self.run_script(after=dict(FINGERPRINT, linksSha256="c" * 64))
        self.assertEqual(done.returncode, 1)
        self.assertIn("| Fingerprints equal | NO |", done.stdout)

    def test_GH41_AC25_a_second_run_that_changes_a_value_fails(self):
        changed = dict(REPEAT, attributes=dict(REPEAT["attributes"], updated=3, unchanged=141967))
        done = self.run_script(repeat=changed)
        self.assertEqual(done.returncode, 1)
        self.assertIn("second run updated 3", done.stderr)


if __name__ == "__main__":
    unittest.main()
