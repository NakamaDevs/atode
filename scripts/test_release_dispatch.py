"""Tests for `release.py dispatch` (issue #78, REL-AC19 to REL-AC22).

Run with `mise run scripts:test`. The Git tests use the temporary repository
of test_release.py. A fake `gh` records each call, so no test reaches GitHub.
"""

from __future__ import annotations

import io
import json
import subprocess
import sys
import tomllib
import unittest
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import release  # noqa: E402
from test_release import ROOT, Repo  # noqa: E402

RUN_URL = "https://github.com/NakamaDevs/atode/actions/runs/{}"


class FakeGh:
    """Answers `run list`, `workflow run`, and `run watch` like gh does."""

    def __init__(self, repo: Repo, runs: list[dict] | None = None, watch_code: int = 0) -> None:
        self.repo = repo
        self.runs = list(runs or [])
        self.watch_code = watch_code
        self.calls: list[list[str]] = []

    def __call__(self, args: list[str]) -> subprocess.CompletedProcess[str]:
        self.calls.append(args)
        out = ""
        code = 0
        if args[:2] == ["run", "list"]:
            out = json.dumps(self.runs)
        elif args[:2] == ["workflow", "run"]:
            sha = self.repo.git("rev-parse", "origin/main")
            self.runs.insert(
                0,
                {"databaseId": 900, "status": "queued", "headSha": sha, "url": RUN_URL.format(900)},
            )
        elif args[:2] == ["run", "watch"]:
            code = self.watch_code
        return subprocess.CompletedProcess(args, code, out, "")

    def dispatched(self) -> list[list[str]]:
        return [c for c in self.calls if c[:2] == ["workflow", "run"]]


class DispatchTest(unittest.TestCase):
    def setUp(self) -> None:
        self.repo = Repo()
        self.addCleanup(self.repo.close)

    def ready(self, version: str = "0.2.0") -> None:
        """A bump with its evidence, pushed: every check passes."""
        self.repo.write("app/pubspec.yaml", f"name: app\nversion: {version}\n")
        self.repo.write("app/manifest.json", f'{{"version": "{version}"}}\n')
        self.repo.evidence(f"app-v{version}")
        self.repo.commit("bump")
        self.repo.git("push", "--quiet", "origin", "main")

    def run_dispatch(self, gh: FakeGh, version: str = "0.2.0") -> tuple[int, str]:
        out = io.StringIO()
        with redirect_stdout(out), redirect_stderr(out):
            code = release.dispatch(
                self.repo.path, "app", version, gh, env=self.repo.env, sleep=lambda _: None
            )
        return code, out.getvalue()

    # REL-AC19

    def test_rel_ac19_a_commit_not_on_origin_main_stops_the_dispatch(self) -> None:
        self.ready()
        self.repo.write("app/main.txt", "two\n")
        self.repo.commit("not pushed")
        gh = FakeGh(self.repo)
        code, out = self.run_dispatch(gh)
        self.assertEqual(code, 1)
        self.assertIn("1 commit that is not on origin/main", out)
        self.assertEqual(gh.dispatched(), [])

    def test_rel_ac19_a_head_behind_origin_main_stops_the_dispatch(self) -> None:
        self.ready()
        self.repo.write("app/main.txt", "two\n")
        self.repo.commit("pushed later")
        self.repo.git("push", "--quiet", "origin", "main")
        self.repo.git("reset", "--quiet", "--hard", "HEAD~1")
        gh = FakeGh(self.repo)
        code, out = self.run_dispatch(gh)
        self.assertEqual(code, 1)
        self.assertIn("behind origin/main", out)
        self.assertEqual(gh.dispatched(), [])

    def test_rel_ac19_an_uncommitted_file_stops_the_dispatch(self) -> None:
        self.ready()
        (self.repo.path / "evidence" / "app-v0.2.0" / "extra.txt").write_text("x\n", encoding="utf-8")
        gh = FakeGh(self.repo)
        code, out = self.run_dispatch(gh)
        self.assertEqual(code, 1)
        self.assertIn("evidence/app-v0.2.0/extra.txt", out)
        self.assertIn("not committed", out)
        self.assertEqual(gh.dispatched(), [])

    # REL-AC20

    def test_rel_ac20_a_version_that_is_not_on_origin_main_stops_the_dispatch(self) -> None:
        self.ready()
        gh = FakeGh(self.repo)
        code, out = self.run_dispatch(gh, version="0.3.0")
        self.assertEqual(code, 1)
        self.assertIn("origin/main has app/pubspec.yaml at version '0.2.0', not '0.3.0'", out)
        self.assertEqual(gh.dispatched(), [])

    def test_rel_ac20_a_release_check_failure_stops_the_dispatch(self) -> None:
        self.ready()
        # The evidence of another release has NOTES.md alone.
        other = self.repo.path / "evidence" / "app-v0.1.9"
        other.mkdir(parents=True)
        (other / "NOTES.md").write_text("## Evidence\n", encoding="utf-8")
        self.repo.commit("broken evidence")
        self.repo.git("push", "--quiet", "origin", "main")
        gh = FakeGh(self.repo)
        code, out = self.run_dispatch(gh)
        self.assertEqual(code, 1)
        self.assertIn("release:check: evidence/app-v0.1.9 has no evidence file next to NOTES.md", out)
        self.assertEqual(gh.dispatched(), [])

    def test_rel_ac20_missing_evidence_stops_the_dispatch(self) -> None:
        # The repository has version 0.2.0 on origin/main and no evidence.
        gh = FakeGh(self.repo)
        code, out = self.run_dispatch(gh)
        self.assertEqual(code, 1)
        self.assertIn("evidence/app-v0.2.0 is missing", out)
        self.assertEqual(gh.dispatched(), [])

    # REL-AC21

    def test_rel_ac21_a_run_in_progress_stops_the_dispatch(self) -> None:
        self.ready()
        busy = {"databaseId": 41, "status": "in_progress", "headSha": "abc", "url": RUN_URL.format(41)}
        done = {"databaseId": 40, "status": "completed", "headSha": "abc", "url": RUN_URL.format(40)}
        gh = FakeGh(self.repo, runs=[busy, done])
        code, out = self.run_dispatch(gh)
        self.assertEqual(code, 1)
        self.assertIn(RUN_URL.format(41), out)
        self.assertNotIn(RUN_URL.format(40), out)
        self.assertEqual(gh.dispatched(), [])

    def test_rel_ac21_a_queued_run_stops_the_dispatch(self) -> None:
        self.ready()
        queued = {"databaseId": 42, "status": "queued", "headSha": "abc", "url": RUN_URL.format(42)}
        gh = FakeGh(self.repo, runs=[queued])
        code, out = self.run_dispatch(gh)
        self.assertEqual(code, 1)
        self.assertIn("queued", out)
        self.assertEqual(gh.dispatched(), [])

    def test_rel_ac19_to_ac21_every_failure_is_printed_at_once(self) -> None:
        self.ready()
        self.repo.write("app/main.txt", "dirty\n")
        busy = {"databaseId": 43, "status": "in_progress", "headSha": "abc", "url": RUN_URL.format(43)}
        gh = FakeGh(self.repo, runs=[busy])
        code, out = self.run_dispatch(gh, version="0.3.0")
        self.assertEqual(code, 1)
        self.assertIn("app/main.txt", out)
        self.assertIn("not '0.3.0'", out)
        self.assertIn(RUN_URL.format(43), out)

    # REL-AC22

    def test_rel_ac22_a_ready_release_is_dispatched_and_watched(self) -> None:
        self.ready()
        old = {"databaseId": 40, "status": "completed", "headSha": "abc", "url": RUN_URL.format(40)}
        gh = FakeGh(self.repo, runs=[old])
        code, out = self.run_dispatch(gh)
        self.assertEqual(code, 0, out)
        self.assertEqual(
            gh.dispatched(),
            [["workflow", "run", "release.yml", "--ref", "main", "-f", "component=app", "-f", "version=0.2.0"]],
        )
        self.assertIn(RUN_URL.format(900), out)
        watch = [c for c in gh.calls if c[:2] == ["run", "watch"]]
        self.assertEqual(watch[0][2], "900")
        self.assertIn("--exit-status", watch[0])

    def test_rel_ac22_the_exit_code_is_the_result_of_the_run(self) -> None:
        self.ready()
        gh = FakeGh(self.repo, watch_code=1)
        code, out = self.run_dispatch(gh)
        self.assertEqual(code, 1)
        self.assertIn(RUN_URL.format(900), out)

    def test_rel_ac22_mise_has_the_release_dispatch_task(self) -> None:
        tasks = tomllib.loads((ROOT / "mise.toml").read_text(encoding="utf-8"))["tasks"]
        self.assertEqual(tasks["release:dispatch"]["run"], "python scripts/release.py dispatch")


if __name__ == "__main__":
    unittest.main()
