"""Tests for the screenshot gallery (GH-46).

GH46-AC6: the release evidence scan finds nothing in docs/screenshots/.
GH46-AC8: `mise run screenshots` exists, and `mise run verify` does not run
it.
"""

from __future__ import annotations

import os
import subprocess
import sys
import tempfile
import tomllib
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "scripts"))

import release  # noqa: E402

GALLERY = ROOT / "docs" / "screenshots"


class GalleryScanTest(unittest.TestCase):
    def test_gh46_ac6_the_evidence_scan_finds_nothing_in_the_gallery(self) -> None:
        files = sorted(entry for entry in GALLERY.iterdir() if entry.is_file())
        self.assertIn("visible-text.txt", [entry.name for entry in files])
        self.assertTrue([entry for entry in files if entry.suffix == ".png"])
        for entry in files:
            with self.subTest(file=entry.name):
                self.assertEqual(release.scan_file(entry, f"docs/screenshots/{entry.name}"), [])

    def test_gh46_ac6_the_scan_would_find_a_token_in_the_text(self) -> None:
        token = "atode_" + "k" * 43
        findings = release.scan_text("visible-text.txt", f"Token\n{token}\n")
        self.assertEqual(len(findings), 1)


class ScreenshotsTaskTest(unittest.TestCase):
    def setUp(self) -> None:
        self.tasks = tomllib.loads((ROOT / "mise.toml").read_text(encoding="utf-8"))["tasks"]

    def test_gh46_ac8_the_task_runs_the_script(self) -> None:
        self.assertEqual(self.tasks["screenshots"]["run"], "scripts/screenshots.sh")
        self.assertTrue((ROOT / "scripts" / "screenshots.sh").is_file())

    def test_gh46_ac8_verify_does_not_capture(self) -> None:
        for name in ("verify", "verify:quick", "dart", "e2e"):
            with self.subTest(task=name):
                run = self.tasks[name]["run"]
                steps = run if isinstance(run, list) else [run]
                self.assertFalse([step for step in steps if "screenshots" in step])

    def test_gh46_ac10_the_script_refuses_a_deployed_server(self) -> None:
        # No mise and no dart on PATH: a script that went past the check
        # would fail with another status and message.
        env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
        env |= {"PATH": "/usr/bin:/bin", "HOME": self.enterContext(tempfile.TemporaryDirectory())}
        env["ATODE_E2E_SERVER_URL"] = "https://atode.example.com"
        result = subprocess.run(
            ["sh", str(ROOT / "scripts" / "screenshots.sh")], env=env, cwd=ROOT, capture_output=True, text=True, timeout=30
        )
        self.assertEqual(result.returncode, 2, result.stderr)
        self.assertIn("never uses a deployed server", result.stderr)

    def test_gh66_ac7_the_script_refuses_a_checkout_with_local_changes(self) -> None:
        # A copy of the script in a new repository with one untracked file.
        # No mise and no dart on PATH: a script that went past the check
        # would fail with another status and message.
        home = self.enterContext(tempfile.TemporaryDirectory())
        repo = Path(self.enterContext(tempfile.TemporaryDirectory()))
        env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
        env |= {"PATH": "/usr/bin:/bin", "HOME": home}
        env.pop("ATODE_E2E_SERVER_URL", None)
        env.pop("ATODE_SCREENSHOTS_DIRTY", None)
        identity = ["-c", "user.name=Test", "-c", "user.email=test@example.com", "-c", "commit.gpgsign=false"]
        (repo / "scripts").mkdir()
        script = repo / "scripts" / "screenshots.sh"
        script.write_bytes((ROOT / "scripts" / "screenshots.sh").read_bytes())
        for command in (["init", "-q"], ["add", "-A"], [*identity, "commit", "-q", "--no-verify", "-m", "start"]):
            subprocess.run(["git", *command], env=env, cwd=repo, check=True, capture_output=True, timeout=30)
        (repo / "new-file.txt").write_text("a local change\n", encoding="utf-8")
        result = subprocess.run(["sh", str(script)], env=env, cwd=repo, capture_output=True, text=True, timeout=30)
        self.assertEqual(result.returncode, 3, result.stderr)
        self.assertIn("local changes", result.stderr)


if __name__ == "__main__":
    unittest.main()
