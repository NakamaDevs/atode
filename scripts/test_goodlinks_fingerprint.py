"""Tests of goodlinks_fingerprint.py with a fake GoodLinks CLI (GH-41)."""

import json
import os
import stat
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).with_name("goodlinks_fingerprint.py")

FAKE = r'''#!/usr/bin/env python3
import json, os, sys
args = sys.argv[1:]
with open(os.environ["FAKE_LOG"], "a") as log:
    log.write(" ".join(args[:2]) + "\n")
if args[:2] not in (["link", "search"], ["highlight", "search"]):
    sys.exit(64)
items = json.load(open(os.environ["FAKE_DATA"]))[args[0]]
offset = int(args[args.index("--offset") + 1])
limit = int(args[args.index("--limit") + 1])
page = items[offset:offset + limit]
print(json.dumps({"data": page, "hasMore": offset + len(page) < len(items)}))
'''


class FingerprintTest(unittest.TestCase):
    def setUp(self):
        self.dir = Path(tempfile.mkdtemp())
        self.bin = self.dir / "goodlinks"
        self.bin.write_text(FAKE)
        self.bin.chmod(self.bin.stat().st_mode | stat.S_IEXEC)
        self.log = self.dir / "log"
        self.data = self.dir / "data.json"

    def run_with(self, links, highlights):
        self.data.write_text(json.dumps({"link": links, "highlight": highlights}))
        env = dict(os.environ, FAKE_LOG=str(self.log), FAKE_DATA=str(self.data))
        done = subprocess.run(
            [sys.executable, str(SCRIPT), "--goodlinks-bin", str(self.bin)],
            capture_output=True, text=True, env=env, check=True,
        )
        return done.stdout

    def test_GH41_counts_and_hashes_only_and_read_only_commands(self):
        links = [{"id": f"id{i}", "url": f"https://secret.example/{i}", "title": "Secret"} for i in range(600)]
        highlights = [{"id": "h1", "linkID": "id1", "content": "Secret text"}]
        out = self.run_with(links, highlights)
        result = json.loads(out)
        self.assertEqual(result["links"], 600)
        self.assertEqual(result["uniqueLinkIds"], 600)
        self.assertEqual(result["highlights"], 1)
        self.assertNotIn("secret", out.lower())
        commands = set(self.log.read_text().split("\n")) - {""}
        self.assertEqual(commands, {"link search", "highlight search"})

    def test_GH41_a_change_changes_the_hash_and_the_order_does_not(self):
        links = [{"id": "a", "starred": False}, {"id": "b", "starred": False}]
        first = json.loads(self.run_with(links, []))
        again = json.loads(self.run_with(list(reversed(links)), []))
        self.assertEqual(first, again)
        changed = json.loads(self.run_with([{"id": "a", "starred": True}, links[1]], []))
        self.assertNotEqual(first["linksSha256"], changed["linksSha256"])


if __name__ == "__main__":
    unittest.main()
