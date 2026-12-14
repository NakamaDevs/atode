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

    def manifest_with(self, middle: str) -> str:
        """The manifest with [middle] in place of a part of the key: the same
        length and alphabet."""
        manifest = json.loads(MANIFEST.read_text(encoding="utf-8"))
        key = manifest["key"]
        manifest["key"] = key[:100] + middle + key[100 + len(middle) :]
        self.assertNotEqual(manifest["key"], key)
        return json.dumps(manifest, indent=2)

    def test_gh53_another_key_in_the_manifest_is_a_finding(self) -> None:
        middle = base64.b64encode(os.urandom(48)).decode()
        self.assertEqual(scan(self.manifest_with(middle)), 1)

    def test_gh56_a_key_with_a_stopword_in_the_manifest_is_a_finding(self) -> None:
        # Random test values, not keys. With the next part of the key, each
        # holds a stopword of the built-in generic-api-key rule (team, file,
        # host), so that rule alone drops the finding (#56).
        for middle in (
            "GDoTCHZOeO33RGU3Bsj6Cc0L8RRIVteAMNwn4QJ9+8Xuge9AmwnJ+Br02KiZUEYp",
            "fykeN0Gmqd8Pb7yn0SPvi1yB/bIP5f9tN3OfilEws8bamme3wj8s9rCaKb86vpPB",
            "1mNNMwopFvTrJB4IN29PtwA2G97/Mv0g0HA4R2HeCaGFDMfEE9chOSTDwt3z2iio",
        ):
            with self.subTest(middle=middle[:12]):
                self.assertEqual(scan(self.manifest_with(middle)), 1)

    def test_gh56_a_key_with_escaped_slashes_in_the_manifest_is_a_finding(self) -> None:
        # JSON can write "/" as "\\/". A random test value, not a key.
        middle = "fykeN0Gmqd8Pb7yn0SPvi1yB/bIP5f9tN3OfilEws8bamme3wj8s9rCaKb86vpPB"
        text = self.manifest_with(middle).replace("/", "\\/")
        self.assertIn("\\/", text)
        self.assertEqual(scan(text), 1)

    def test_m8_ac3_the_rule_is_in_the_config(self) -> None:
        self.assertIn('id = "atode-api-token"', CONFIG.read_text(encoding="utf-8"))


if __name__ == "__main__":
    unittest.main()
