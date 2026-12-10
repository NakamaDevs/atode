"""Tests for the atode-api-token gitleaks rule (M8-AC3).

Run with `mise run scripts:test`. The fake token is built at test time, so
no token-shaped value is committed. gitleaks reads from stdin only: no git.
"""

from __future__ import annotations

import base64
import json
import os
import shutil
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CONFIG = ROOT / ".gitleaks.toml"
MANIFEST = ROOT / "apps" / "chrome_extension" / "web" / "manifest.json"


def scan(text: str) -> int:
    gitleaks = shutil.which("gitleaks")
    if gitleaks is None:
        raise unittest.SkipTest("gitleaks is not on PATH")
    return subprocess.run(
        [gitleaks, "stdin", "--config", str(CONFIG), "--redact=100", "--no-banner"],
        input=text,
        text=True,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        check=False,
    ).returncode


def fake_token() -> str:
    body = base64.urlsafe_b64encode(os.urandom(32)).decode().rstrip("=")
    return "atode" + "_" + body


class GitleaksRuleTest(unittest.TestCase):
    def test_m8_ac3_a_generated_token_is_a_finding(self) -> None:
        self.assertEqual(scan(f"saved {fake_token()} here\n"), 1)

    def test_m8_ac3_the_prefix_alone_is_not_a_finding(self) -> None:
        self.assertEqual(scan("The format is atode_ plus 43 characters.\n"), 0)

    def test_m9_an_all_a_placeholder_is_not_a_finding(self) -> None:
        # Agent transcripts under refs/entire/* quote the placeholder that
        # the M9 tests build at run time.
        placeholder = "atode" + "_" + "A" * 43
        self.assertEqual(scan(f"token = '{placeholder}';\n"), 0)

    def test_m9_a_token_that_is_almost_all_a_is_a_finding(self) -> None:
        for body in ("A" * 42 + "B", "B" + "A" * 42, "A" * 21 + "x" + "A" * 21):
            with self.subTest(body=body):
                self.assertEqual(scan(f"token = '{'atode' + '_' + body}';\n"), 1)

    def test_gh53_the_public_key_of_the_manifest_is_not_a_finding(self) -> None:
        self.assertEqual(scan(MANIFEST.read_text(encoding="utf-8")), 0)

    def test_gh53_another_key_in_the_manifest_is_a_finding(self) -> None:
        manifest = json.loads(MANIFEST.read_text(encoding="utf-8"))
        key = manifest["key"]
        # The same length and alphabet, with the middle part random.
        middle = base64.b64encode(os.urandom(48)).decode()
        manifest["key"] = key[:100] + middle + key[100 + len(middle) :]
        self.assertNotEqual(manifest["key"], key)
        self.assertEqual(scan(json.dumps(manifest, indent=2)), 1)

    def test_m8_ac3_the_rule_is_in_the_config(self) -> None:
        self.assertIn('id = "atode-api-token"', CONFIG.read_text(encoding="utf-8"))


if __name__ == "__main__":
    unittest.main()
