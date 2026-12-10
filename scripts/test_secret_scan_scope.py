"""Tests for the scope of `secrets history` (#49). Run with `mise run scripts:test`.

The owner decided on 2026-12-09 that the history scan reads only published
history: HEAD, main, and tags. It must never read refs/entire/* or other
local-only refs. Each test builds a temporary repository with the GIT_*
variables cleared and a temporary HOME. The fake tokens are built at test
time, so no token-shaped value is committed.
"""

from __future__ import annotations

import base64
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCRIPT = ROOT / "scripts" / "nakama_governance.py"


def fake_token() -> str:
    body = base64.urlsafe_b64encode(os.urandom(32)).decode().rstrip("=")
    return "atode" + "_" + body


class SecretScanScopeTest(unittest.TestCase):
    def setUp(self) -> None:
        if shutil.which("gitleaks") is None:
            raise unittest.SkipTest("gitleaks is not on PATH")
        self.tmp = Path(tempfile.mkdtemp(prefix="atode-scan-scope-"))
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.home = self.tmp / "home"
        self.home.mkdir()
        self.repo = self.tmp / "repo"
        self.repo.mkdir()
        self.env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
        self.env.update({"HOME": str(self.home), "GIT_CONFIG_NOSYSTEM": "1"})
        hooks = self.tmp / "hooks"
        hooks.mkdir()
        self.git("init", "-q", "-b", "main")
        self.git("config", "core.hooksPath", str(hooks))
        self.git("config", "user.name", "Test")
        self.git("config", "user.email", "test@example.com")
        self.git("config", "commit.gpgsign", "false")
        self.git("config", "tag.gpgsign", "false")
        shutil.copy(ROOT / ".gitleaks.toml", self.repo / ".gitleaks.toml")
        self.git("add", ".gitleaks.toml")
        self.git("commit", "-q", "-m", "test: seed the config")

    def git(self, *args: str) -> str:
        return subprocess.run(
            ["git", *args], cwd=self.repo, env=self.env, check=True,
            capture_output=True, text=True,
        ).stdout.strip()

    def commit_on_side(self, name: str) -> str:
        """Commits a file with a fake token on no branch, and returns its SHA."""
        path = self.tmp / "leak.txt"
        path.write_text(f"token = {fake_token()}\n", encoding="utf-8")
        blob = subprocess.run(
            ["git", "hash-object", "-w", str(path)], cwd=self.repo, env=self.env,
            check=True, capture_output=True, text=True,
        ).stdout.strip()
        tree = subprocess.run(
            ["git", "mktree"], cwd=self.repo, env=self.env, check=True,
            input=f"100644 blob {blob}\t{name}\n", capture_output=True, text=True,
        ).stdout.strip()
        return self.git("commit-tree", tree, "-p", "HEAD", "-m", f"test: {name}")

    def scan(self) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [shutil.which("python3") or "python3", str(SCRIPT), "secrets", "history"],
            cwd=self.repo, env=self.env, capture_output=True, text=True,
            check=False, timeout=120,
        )

    def test_GH49_a_clean_history_passes(self) -> None:
        result = self.scan()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_GH49_a_token_only_in_refs_entire_is_not_scanned(self) -> None:
        sha = self.commit_on_side("transcript.jsonl")
        self.git("update-ref", "refs/entire/checkpoints/cg/TEST", sha)
        result = self.scan()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_GH49_a_token_only_on_another_local_branch_is_not_scanned(self) -> None:
        sha = self.commit_on_side("other.txt")
        self.git("update-ref", "refs/heads/other", sha)
        result = self.scan()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_GH49_a_token_on_head_is_found(self) -> None:
        sha = self.commit_on_side("head.txt")
        self.git("reset", "-q", "--hard", sha)
        result = self.scan()
        self.assertNotEqual(result.returncode, 0, "a token on HEAD was not found")

    def test_GH49_a_token_on_head_of_a_work_branch_is_found(self) -> None:
        self.git("checkout", "-q", "-b", "feat/work")
        sha = self.commit_on_side("work.txt")
        self.git("reset", "-q", "--hard", sha)
        result = self.scan()
        self.assertNotEqual(result.returncode, 0, "a token on HEAD was not found")

    def test_GH49_a_token_on_main_is_found_from_another_branch(self) -> None:
        sha = self.commit_on_side("main.txt")
        self.git("update-ref", "refs/heads/main", sha)
        self.git("checkout", "-q", "--detach", "HEAD~1")
        result = self.scan()
        self.assertNotEqual(result.returncode, 0, "a token on main was not found")

    def test_GH49_a_token_in_a_tag_is_found(self) -> None:
        sha = self.commit_on_side("tagged.txt")
        self.git("tag", "v0.0.1", sha)
        result = self.scan()
        self.assertNotEqual(result.returncode, 0, "a token in a tag was not found")


if __name__ == "__main__":
    unittest.main()
