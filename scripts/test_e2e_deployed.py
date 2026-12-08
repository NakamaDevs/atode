"""Tests for scripts/e2e-deployed.sh (M7-AC10, M7-AC11). Run with `mise run scripts:test`.

The script runs with a fake `ssh` that hands out a token, and a fake E2E
script (ATODE_E2E_SCRIPT) that records what it got.
"""

from __future__ import annotations

import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TOKEN = "e" * 64

FAKE_SSH = """#!/bin/sh
echo "ssh $*" >>"$FAKE_LOG"
echo "$FAKE_TOKEN"
"""

FAKE_E2E = """#!/bin/sh
{
  echo "args: $*"
  echo "url: $ATODE_E2E_SERVER_URL"
  [ "$ATODE_E2E_TOKEN" = "$FAKE_TOKEN" ] && echo "token: right" || echo "token: wrong"
  echo "output: $ATODE_E2E_OUTPUT"
} >>"$FAKE_LOG"
echo "E2E ran" >"$ATODE_E2E_OUTPUT"
[ -n "${FAKE_LEAK:-}" ] && echo "leak $ATODE_E2E_TOKEN" >>"$ATODE_E2E_OUTPUT"
exit "${FAKE_E2E_STATUS:-0}"
"""


class RedactTest(unittest.TestCase):
    """scripts/redact.sh hides the token that e2e.sh output could hold, for
    example in a failed expect() that prints the stored settings."""

    def redact(self, text: str, token: str) -> str:
        result = subprocess.run(
            ["sh", str(ROOT / "scripts" / "redact.sh")], input=text,
            env={"PATH": "/usr/bin:/bin", "ATODE_REDACT": token},
            capture_output=True, text=True, check=True, timeout=30,
        )
        return result.stdout

    def test_M7_AC10_replaces_every_copy_of_the_token(self) -> None:
        text = f"Expected: null\n  Actual: {{serverUrl: x, token: {TOKEN}}} {TOKEN}\nok\n"
        out = self.redact(text, TOKEN)
        self.assertNotIn(TOKEN, out)
        self.assertEqual(out.count("<redacted>"), 2)
        self.assertTrue(out.endswith("ok\n"))

    def test_M7_AC10_passes_text_through_without_a_token(self) -> None:
        self.assertEqual(self.redact("a.b*c\n", ""), "a.b*c\n")


class E2EScriptTest(unittest.TestCase):
    def test_M7_AC10_e2e_sh_redacts_before_it_writes_or_prints(self) -> None:
        script = (ROOT / "scripts" / "e2e.sh").read_text(encoding="utf-8")
        self.assertIn("ATODE_REDACT=${ATODE_E2E_TOKEN:-} sh scripts/redact.sh", script)


class E2EDeployedTest(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.tmp, True)
        (self.tmp / "bin").mkdir()
        for name, body in (("ssh", FAKE_SSH), ("fake-e2e.sh", FAKE_E2E)):
            (self.tmp / "bin" / name).write_text(body, encoding="utf-8")
            (self.tmp / "bin" / name).chmod(0o755)
        self.evidence = self.tmp / "evidence"
        self.log = self.tmp / "calls.log"
        self.log.touch()

    def run_script(self, **env: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            ["sh", str(ROOT / "scripts" / "e2e-deployed.sh")],
            cwd=ROOT,
            env={
                "PATH": f"{self.tmp / 'bin'}:/usr/bin:/bin",
                "HOME": str(self.tmp),
                "ATODE_EVIDENCE_DIR": str(self.evidence),
                "ATODE_E2E_SCRIPT": str(self.tmp / "bin" / "fake-e2e.sh"),
                "FAKE_TOKEN": TOKEN,
                "FAKE_LOG": str(self.log),
                **env,
            },
            capture_output=True, text=True, check=False, timeout=60,
        )

    def test_M7_AC11_runs_the_e2e_against_the_deployed_server(self) -> None:
        result = self.run_script()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        calls = self.log.read_text()
        self.assertIn("url: https://atode.nakamadevs.com/", calls)
        self.assertIn("token: right", calls)
        self.assertIn(f"output: {self.evidence}/e2e-deployed-output.txt", calls)
        self.assertIn("ssh atode-hdd.exe.xyz cat atode/shared/api-token", calls)

    def test_M7_AC11_fails_when_the_e2e_fails(self) -> None:
        result = self.run_script(FAKE_E2E_STATUS="1")
        self.assertNotEqual(result.returncode, 0)

    def test_M7_AC10_passes_the_token_only_in_the_environment(self) -> None:
        result = self.run_script()
        self.assertNotIn(TOKEN, result.stdout + result.stderr)
        self.assertNotIn(TOKEN, self.log.read_text())
        output = (self.evidence / "e2e-deployed-output.txt").read_text()
        self.assertIn("PASS no evidence file holds the token", output)

    def test_M7_AC10_fails_when_the_output_holds_the_token(self) -> None:
        result = self.run_script(FAKE_LEAK="1")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("FAIL an evidence file holds the token: e2e-deployed-output.txt", result.stdout)
        self.assertNotIn(TOKEN, result.stdout + result.stderr)


if __name__ == "__main__":
    unittest.main()
