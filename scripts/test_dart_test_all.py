"""Tests for scripts/dart_test_all.py. Run with `mise run scripts:test`."""

from __future__ import annotations

import io
import os
import signal
import subprocess
import sys
import tempfile
import time
import unittest
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path
from unittest import mock

import dart_test_all as runner


class WorkspaceMembersTest(unittest.TestCase):
    def test_indented_block_list(self) -> None:
        pubspec = "name: x\nworkspace:\n  - packages/a\n  # note\n  - 'apps/b'\nother: 1\n"
        self.assertEqual(runner.workspace_members(pubspec), ["packages/a", "apps/b"])

    def test_list_without_indent(self) -> None:
        # Valid YAML, and pub accepts it. It must not read as "no members".
        pubspec = "workspace:\n- packages/a\n- apps/b\n"
        self.assertEqual(runner.workspace_members(pubspec), ["packages/a", "apps/b"])

    def test_inline_empty_list(self) -> None:
        self.assertEqual(runner.workspace_members("workspace: []\n"), [])

    def test_block_with_no_entries_fails(self) -> None:
        with self.assertRaises(SystemExit):
            runner.workspace_members("workspace:\ndependencies:\n  a: 1\n")

    def test_missing_key_fails(self) -> None:
        with self.assertRaises(SystemExit):
            runner.workspace_members("name: x\n")


class UnlistedMembersTest(unittest.TestCase):
    def test_reports_workspace_packages_that_are_not_listed(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            for member, resolution in [
                ("packages/listed", "resolution: workspace\n"),
                ("packages/forgotten", "resolution: workspace\n"),
                ("apps/standalone", ""),
            ]:
                (root / member).mkdir(parents=True)
                (root / member / "pubspec.yaml").write_text(
                    f"name: {Path(member).name}\n{resolution}", encoding="utf-8"
                )
            self.assertEqual(
                runner.unlisted_members(root, ["packages/listed"]),
                ["packages/forgotten"],
            )


ROOT = Path(__file__).resolve().parent.parent


class TestCommandTest(unittest.TestCase):
    def test_gh6_ac1_dart_test_yaml_picks_the_platforms(self) -> None:
        self.assertEqual(runner.test_command("packages/a"), ["dart", "test"])
        self.assertEqual(runner.test_command("packages/atode_server"), ["dart", "test"])
        self.assertEqual(runner.test_command("apps/b"), ["dart", "test"])


class PlatformsTest(unittest.TestCase):
    def test_reads_the_inline_list(self) -> None:
        text = "# note\nplatforms: [vm, chrome] # both\ntags:\n  x: {}\n"
        self.assertEqual(runner.yaml_platforms(text), ["vm", "chrome"])

    def test_reads_the_block_list(self) -> None:
        text = "platforms:\n  - vm\n  # note\n  - 'chrome'\nconcurrency: 1\n"
        self.assertEqual(runner.yaml_platforms(text), ["vm", "chrome"])

    def test_no_key_reads_as_none(self) -> None:
        self.assertIsNone(runner.yaml_platforms("tags:\n  x: {}\n"))

    def _problems(self, files: dict[str, str | None]) -> list[str]:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            for member, text in files.items():
                (root / member).mkdir(parents=True)
                if text is not None:
                    (root / member / "dart_test.yaml").write_text(text, encoding="utf-8")
            return runner.platform_problems(root, list(files))

    def test_gh6_ac2_shared_package_needs_vm_and_chrome(self) -> None:
        problems = self._problems(
            {
                "packages/good": "platforms: [vm, chrome]\n",
                "packages/no_chrome": "platforms: [vm]\n",
                "packages/no_vm": "platforms:\n  - chrome\n",
                "packages/no_key": "concurrency: 1\n",
                "packages/no_file": None,
                "apps/anything": "platforms: [vm]\n",
            }
        )
        self.assertEqual(
            [problem.split(":")[0] for problem in problems],
            ["packages/no_chrome", "packages/no_vm", "packages/no_key", "packages/no_file"],
        )

    def test_gh6_ac3_server_needs_vm_only(self) -> None:
        self.assertEqual(self._problems({"packages/atode_server": "platforms: [vm]\n"}), [])
        problems = self._problems({"packages/atode_server": "platforms: [chrome]\n"})
        self.assertEqual(len(problems), 1)
        self.assertTrue(problems[0].startswith("packages/atode_server:"))

    def test_gh6_ac4_repository_packages_pass(self) -> None:
        members = runner.workspace_members((ROOT / "pubspec.yaml").read_text(encoding="utf-8"))
        self.assertIn("packages/atode_server", members)
        self.assertEqual(runner.platform_problems(ROOT, members), [])

    def test_gh6_ac2_main_fails_before_any_test_runs(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "pubspec.yaml").write_text("workspace:\n  - packages/a\n", encoding="utf-8")
            (root / "packages/a/test").mkdir(parents=True)
            (root / "packages/a/pubspec.yaml").write_text(
                "name: a\nresolution: workspace\n", encoding="utf-8"
            )
            (root / "packages/a/dart_test.yaml").write_text("platforms: [vm]\n", encoding="utf-8")
            calls: list[list[str]] = []
            with mock.patch.object(runner, "ROOT", root), mock.patch.object(
                runner, "install_signal_handlers"
            ), mock.patch.object(
                runner, "run_member", side_effect=lambda *a, **k: calls.append(a) or True
            ), redirect_stderr(io.StringIO()) as err:
                self.assertEqual(runner.main(), 1)
            self.assertEqual(calls, [])
            self.assertIn("packages/a", err.getvalue())


class AgentsTest(unittest.TestCase):
    def test_gh6_ac5_agents_md_states_the_server_exception(self) -> None:
        text = " ".join((ROOT / "AGENTS.md").read_text(encoding="utf-8").split())
        self.assertIn("`packages/atode_server` is the only member of `packages/` that may use `dart:io`", text)
        self.assertIn("its tests run on the VM only", text)


class TimeLimitTest(unittest.TestCase):
    def test_gh6_ac7_default_limit_is_600_seconds(self) -> None:
        self.assertEqual(runner.time_limit({}), 600)

    def test_gh6_ac7_environment_sets_the_limit(self) -> None:
        self.assertEqual(runner.time_limit({"ATODE_DART_TEST_TIMEOUT_SECONDS": "42"}), 42)

    def test_gh6_ac7_bad_values_fail(self) -> None:
        for value in ["0", "-1", "abc", "", "1.5"]:
            with self.subTest(value=value), self.assertRaises(SystemExit):
                runner.time_limit({"ATODE_DART_TEST_TIMEOUT_SECONDS": value})

    def test_gh6_ac6_a_run_over_the_limit_fails_and_stops_its_children(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            marker = Path(directory) / "child.pid"
            # The parent starts a child that sleeps too, so the test can check
            # that the whole process group stops, not only the parent.
            script = f"sleep 30 & echo $! > {marker}; wait"
            start = time.monotonic()
            with redirect_stderr(io.StringIO()) as err:
                passed = runner.run_member("packages/slow", ["sh", "-c", script], Path(directory), 1)
            self.assertFalse(passed)
            self.assertLess(time.monotonic() - start, 30)
            self.assertIn("packages/slow", err.getvalue())
            self.assertIn("1 seconds", err.getvalue())
            child = int(marker.read_text().strip())
            for _ in range(100):
                try:
                    os.kill(child, 0)
                except ProcessLookupError:
                    break
                time.sleep(0.1)
            else:
                self.fail(f"child process {child} still runs")

    def test_gh6_ac6_a_signal_to_the_runner_stops_the_test_processes(self) -> None:
        # The tests run in their own process group, so a SIGTERM or SIGHUP to
        # the runner (a closed terminal tab, a killed mise) must stop them too.
        for sig in (signal.SIGTERM, signal.SIGHUP):
            with self.subTest(sig=sig.name), tempfile.TemporaryDirectory() as directory:
                marker = Path(directory) / "child.pid"
                code = (
                    "import sys; from pathlib import Path; sys.path.insert(0, sys.argv[1]);"
                    "import dart_test_all as r; r.install_signal_handlers();"
                    f"r.run_member('apps/x', ['sh', '-c', 'echo $$ > {marker}; exec sleep 30'], Path(sys.argv[2]), 60)"
                )
                runner_process = subprocess.Popen(
                    [sys.executable, "-c", code, str(Path(__file__).parent), directory],
                    stderr=subprocess.DEVNULL,
                )
                for _ in range(600):
                    if marker.exists() and marker.read_text().strip():
                        break
                    time.sleep(0.05)
                child = int(marker.read_text().strip())
                runner_process.send_signal(sig)
                # Generous waits: verify often runs on a loaded machine.
                self.assertNotEqual(runner_process.wait(timeout=30), 0)
                for _ in range(100):
                    try:
                        os.kill(child, 0)
                    except ProcessLookupError:
                        break
                    time.sleep(0.1)
                else:
                    os.kill(child, signal.SIGKILL)
                    self.fail(f"child process {child} still runs after {sig.name}")

    def test_gh6_ac6_results_follow_the_exit_status(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            self.assertTrue(runner.run_member("apps/x", ["true"], Path(directory), 10))
            self.assertFalse(runner.run_member("apps/x", ["false"], Path(directory), 10))

    def test_gh6_ac6_main_continues_after_a_timeout(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "pubspec.yaml").write_text("workspace:\n  - apps/a\n  - apps/b\n", encoding="utf-8")
            for member in ["apps/a", "apps/b"]:
                (root / member / "test").mkdir(parents=True)
            seen: list[str] = []

            def fake_run(member: str, command: list[str], directory: Path, limit: int) -> bool:
                seen.append(member)
                return member != "apps/a"

            with mock.patch.object(runner, "ROOT", root), mock.patch.object(
                runner, "install_signal_handlers"
            ), mock.patch.object(
                runner, "run_member", side_effect=fake_run
            ), redirect_stderr(io.StringIO()), redirect_stdout(io.StringIO()):
                self.assertEqual(runner.main(), 1)
            self.assertEqual(seen, ["apps/a", "apps/b"])


if __name__ == "__main__":
    unittest.main()
