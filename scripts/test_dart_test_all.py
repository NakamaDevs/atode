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
from collections.abc import Callable, Iterator
from contextlib import contextmanager, redirect_stderr, redirect_stdout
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

    def test_gh34_ac1_cli_needs_vm_only(self) -> None:
        self.assertEqual(self._problems({"packages/atode_cli": "platforms: [vm]\n"}), [])
        problems = self._problems({"packages/atode_cli": "platforms: [chrome]\n"})
        self.assertEqual(len(problems), 1)
        self.assertTrue(problems[0].startswith("packages/atode_cli:"))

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
        self.assertIn(
            "`packages/atode_server` and `packages/atode_cli` are the only members of `packages/` that may use `dart:io`",
            text,
        )
        self.assertIn("their tests run on the VM only", text)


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

    def test_gh6_ac6_a_group_of_exited_processes_is_not_an_error(self) -> None:
        # macOS answers EPERM when every member of the group has exited but
        # is not reaped yet. That group is gone, so stopping it must not fail.
        process = mock.Mock(pid=12345)
        for error in (ProcessLookupError(), PermissionError()):
            with self.subTest(error=type(error).__name__), mock.patch.object(
                runner.os, "killpg", side_effect=error
            ):
                runner.stop_group(process, signal.SIGKILL)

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

            def fake_run(
                member: str, command: list[str], directory: Path, limit: int, **kwargs: object
            ) -> bool:
                seen.append(member)
                return member != "apps/a"

            with mock.patch.object(runner, "ROOT", root), mock.patch.object(
                runner, "install_signal_handlers"
            ), mock.patch.object(
                runner, "run_member", side_effect=fake_run
            ), redirect_stderr(io.StringIO()), redirect_stdout(io.StringIO()):
                self.assertEqual(runner.main(), 1)
            self.assertEqual(seen, ["apps/a", "apps/b"])


class StallTest(unittest.TestCase):
    """GH-91: a member that prints nothing stops early, with a record."""

    def run_quiet(self, script: str, limit: int, stall: int, record: Path) -> tuple[bool, float, str, bytes]:
        out = io.BytesIO()
        start = time.monotonic()
        with redirect_stderr(io.StringIO()) as err:
            passed = runner.run_member(
                "packages/quiet", ["sh", "-c", script], record, limit,
                stall=stall, output=out, record_dir=record,
            )
        return passed, time.monotonic() - start, err.getvalue(), out.getvalue()

    def test_gh91_ac1_a_member_that_prints_nothing_stops_at_the_stall_limit(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            marker = Path(directory) / "child.pid"
            script = f"echo started; sleep 30 & echo $! > {marker}; wait"
            passed, took, err, out = self.run_quiet(script, 60, 1, Path(directory))
            self.assertFalse(passed)
            self.assertLess(took, 20)
            self.assertIn("packages/quiet", err)
            self.assertIn("printed nothing for 1 seconds", err)
            self.assertIn(b"started", out)
            child = int(marker.read_text().strip())
            for _ in range(100):
                try:
                    os.kill(child, 0)
                except ProcessLookupError:
                    break
                time.sleep(0.1)
            else:
                self.fail(f"child process {child} still runs")

    def test_gh91_ac1_main_passes_the_stall_limit_to_each_member(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "pubspec.yaml").write_text("workspace:\n  - apps/a\n", encoding="utf-8")
            (root / "apps/a/test").mkdir(parents=True)
            seen: list[object] = []

            def fake_run(member: str, command: list[str], directory: Path, limit: int, **kwargs: object) -> bool:
                seen.append(kwargs.get("stall"))
                return True

            with mock.patch.object(runner, "ROOT", root), mock.patch.object(
                runner, "install_signal_handlers"
            ), mock.patch.object(runner, "run_member", side_effect=fake_run), mock.patch.dict(
                os.environ, {"ATODE_DART_TEST_STALL_SECONDS": "7"}
            ), redirect_stdout(io.StringIO()):
                self.assertEqual(runner.main(), 0)
            self.assertEqual(seen, [7])

    def test_gh91_ac2_the_stall_limit_comes_from_the_environment(self) -> None:
        self.assertEqual(runner.stall_limit({}), 120)
        self.assertEqual(runner.stall_limit({"ATODE_DART_TEST_STALL_SECONDS": "42"}), 42)
        for value in ["0", "-1", "abc", "", "1.5"]:
            with self.subTest(value=value), self.assertRaises(SystemExit):
                runner.stall_limit({"ATODE_DART_TEST_STALL_SECONDS": value})

    def test_gh91_ac3_each_line_of_a_member_reaches_the_output_unchanged(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            out = io.BytesIO()
            script = "printf 'one\\n'; sleep 0.3; printf 'two \\342\\234\\223\\n'; printf 'three' >&2"
            self.assertTrue(
                runner.run_member("apps/x", ["sh", "-c", script], Path(directory), 10, stall=5, output=out)
            )
            self.assertEqual(out.getvalue(), "one\ntwo \u2713\nthree".encode())

    def test_gh91_ac4_a_member_that_prints_still_stops_at_the_time_limit(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            script = "while true; do echo tick; sleep 0.2; done"
            passed, took, err, _ = self.run_quiet(script, 2, 1, Path(directory))
            self.assertFalse(passed)
            self.assertLess(took, 20)
            self.assertIn("ran longer than 2 seconds", err)
            self.assertNotIn("printed nothing", err)
        self.assertEqual(runner.time_limit({}), 600)

    def test_gh91_ac5_a_stopped_member_leaves_a_record_of_its_processes(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            record = Path(directory)
            script = "exec sleep 37"
            passed, _, err, _ = self.run_quiet(script, 60, 1, record)
            self.assertFalse(passed)
            path = record / "dart-test-stop-packages-quiet.txt"
            self.assertIn(str(path), err)
            text = path.read_text(encoding="utf-8")
            self.assertIn("packages/quiet", text)
            self.assertRegex(text, r"(?m)^\s*PID\s+PPID\s+ELAPSED\s+STAT\s+COMMAND")
            self.assertRegex(text, r"(?m)^\s*\d+\s+\d+\s+\S+\s+\S+\s+sleep 37$")
            if sys.platform == "darwin":
                self.assertIn("Call graph:", text)

    def test_gh91_ac5_a_record_at_the_time_limit_too(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            record = Path(directory)
            passed, _, err, _ = self.run_quiet("while true; do echo tick; sleep 0.2; done", 1, 60, record)
            self.assertFalse(passed)
            self.assertTrue((record / "dart-test-stop-packages-quiet.txt").is_file())


def lane_root(members: list[str]) -> Path:
    """A workspace with these members, each with a test/ directory."""
    root = Path(tempfile.mkdtemp())
    listed = "".join(f"  - {m}\n" for m in members)
    (root / "pubspec.yaml").write_text(f"workspace:\n{listed}", encoding="utf-8")
    for member in members:
        (root / member / "test").mkdir(parents=True)
        if member.startswith("packages/"):
            (root / member / "dart_test.yaml").write_text("platforms: [vm, chrome]\n", encoding="utf-8")
    return root


@contextmanager
def no_database(docker: object) -> Iterator[str]:
    yield "atode_test_fake"


class LanesTest(unittest.TestCase):
    """GH91-AC8: the server tests run beside the other members."""

    MEMBERS = ["packages/atode_core", "packages/atode_server", "apps/a"]

    def run_main(self, fake_run: Callable[..., bool]) -> tuple[int, bytes]:
        root = lane_root(self.MEMBERS)
        raw = io.BytesIO()
        text = io.TextIOWrapper(raw, encoding="utf-8", write_through=True)
        with mock.patch.object(runner, "ROOT", root), mock.patch.object(
            runner, "install_signal_handlers"
        ), mock.patch.object(runner, "run_member", side_effect=fake_run), mock.patch.object(
            runner, "run_database", no_database
        ), mock.patch.object(runner.sys, "stdout", text), redirect_stderr(io.StringIO()):
            code = runner.main()
        return code, raw.getvalue()

    def test_gh91_ac8_the_server_runs_at_the_same_time_as_the_others(self) -> None:
        spans: dict[str, tuple[float, float]] = {}

        def fake_run(member: str, command: list[str], directory: Path, limit: int, **kwargs: object) -> bool:
            start = time.monotonic()
            time.sleep(0.6)
            spans[member] = (start, time.monotonic())
            return True

        start = time.monotonic()
        code, _ = self.run_main(fake_run)
        self.assertEqual(code, 0)
        self.assertLess(time.monotonic() - start, 1.6)
        server = spans["packages/atode_server"]
        core = spans["packages/atode_core"]
        a = spans["apps/a"]
        self.assertLess(server[0], core[1])
        self.assertLessEqual(core[1], a[0])

    def test_gh91_ac8_the_output_of_each_member_prints_whole(self) -> None:
        def fake_run(member: str, command: list[str], directory: Path, limit: int, **kwargs: object) -> bool:
            out = kwargs["output"]
            for n in range(3):
                out.write(f"{member} {n}\n".encode())
                time.sleep(0.1)
            return member != "apps/a"

        code, raw = self.run_main(fake_run)
        self.assertEqual(code, 1)
        text = raw.decode()
        for member in self.MEMBERS:
            self.assertIn(f"{member} 0\n{member} 1\n{member} 2\n", text)
        self.assertIn("packages/atode_server: dart test", text)

    def test_gh91_ac8_each_member_keeps_its_time_and_stall_limits(self) -> None:
        seen: list[tuple[int, object]] = []

        def fake_run(member: str, command: list[str], directory: Path, limit: int, **kwargs: object) -> bool:
            seen.append((limit, kwargs.get("stall")))
            return True

        with mock.patch.dict(os.environ, {"ATODE_DART_TEST_STALL_SECONDS": "9", "ATODE_DART_TEST_TIMEOUT_SECONDS": "33"}):
            self.run_main(fake_run)
        self.assertEqual(seen, [(33, 9)] * 3)

    def test_gh91_ac8_a_stop_of_the_runner_stops_both_lanes(self) -> None:
        root = lane_root(["packages/atode_server", "apps/a"])
        marker = root / "pids"
        code = (
            "import sys; from pathlib import Path; from contextlib import contextmanager;"
            "sys.path.insert(0, sys.argv[1]); import dart_test_all as r;"
            "r.ROOT = Path(sys.argv[2]);"
            "r.run_database = contextmanager(lambda docker: (yield 'atode_test_fake'));"
            f"r.test_command = lambda m: ['sh', '-c', 'echo $$ >> {marker}; exec sleep 300'];"
            "sys.exit(r.main())"
        )
        process = subprocess.Popen(
            [sys.executable, "-c", code, str(Path(__file__).parent), str(root)],
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
        )
        for _ in range(400):
            if marker.exists() and len(marker.read_text().split()) == 2:
                break
            time.sleep(0.05)
        pids = [int(p) for p in marker.read_text().split()] if marker.exists() else []
        if len(pids) != 2:
            process.kill()
            for pid in pids:
                os.kill(pid, signal.SIGKILL)
            self.fail(f"both lanes did not start in 20 seconds: {pids}")
        process.send_signal(signal.SIGTERM)
        self.assertNotEqual(process.wait(timeout=30), 0)
        for pid in pids:
            for _ in range(100):
                try:
                    os.kill(pid, 0)
                except ProcessLookupError:
                    break
                time.sleep(0.1)
            else:
                os.kill(pid, signal.SIGKILL)
                self.fail(f"test process {pid} still runs after SIGTERM")


def selection_root() -> Path:
    """A workspace: core <- sync <- client <- web, core <- mcp, e2e reads README.md."""
    root = Path(tempfile.mkdtemp())
    packages = {
        "packages/atode_core": ("atode_core", []),
        "packages/atode_sync": ("atode_sync", ["atode_core"]),
        "packages/atode_client": ("atode_client", ["atode_core", "atode_sync"]),
        "packages/atode_mcp": ("atode_mcp", ["atode_core"]),
        "apps/web": ("atode_web", ["atode_client"]),
        "e2e": ("atode_e2e", []),
    }
    (root / "pubspec.yaml").write_text(
        "workspace:\n" + "".join(f"  - {m}\n" for m in packages), encoding="utf-8"
    )
    for member, (name, deps) in packages.items():
        (root / member / "test").mkdir(parents=True)
        lines = [f"name: {name}", "resolution: workspace", "dependencies:"]
        lines += [f"  {d}: any" for d in deps] or ["  path: ^1.9.0"]
        lines += ["dev_dependencies:", "  test: ^1.25.0"]
        (root / member / "pubspec.yaml").write_text("\n".join(lines) + "\n", encoding="utf-8")
        if member.startswith("packages/"):
            (root / member / "dart_test.yaml").write_text("platforms: [vm, chrome]\n", encoding="utf-8")
    return root


class SelectionTest(unittest.TestCase):
    """GH92-AC11 to AC16: test only the Dart members a change can affect."""

    def setUp(self) -> None:
        self.root = selection_root()
        self.members = runner.workspace_members((self.root / "pubspec.yaml").read_text(encoding="utf-8"))
        self.dependencies = runner.member_dependencies(self.root, self.members)

    def select(self, changed: list[str]) -> list[str]:
        return runner.select_members(self.members, self.dependencies, changed)[0]

    def test_gh92_ac11_reads_the_workspace_dependencies(self) -> None:
        self.assertEqual(self.dependencies["apps/web"], {"packages/atode_client"})
        self.assertEqual(self.dependencies["packages/atode_client"], {"packages/atode_core", "packages/atode_sync"})
        self.assertEqual(self.dependencies["packages/atode_core"], set())

    def test_gh92_ac11_a_change_runs_its_member_and_each_member_that_depends_on_it(self) -> None:
        self.assertEqual(
            self.select(["packages/atode_sync/lib/src/a.dart"]),
            ["packages/atode_sync", "packages/atode_client", "apps/web"],
        )
        self.assertEqual(self.select(["apps/web/test/a_test.dart"]), ["apps/web"])
        self.assertEqual(
            self.select(["packages/atode_core/pubspec.yaml"]),
            ["packages/atode_core", "packages/atode_sync", "packages/atode_client", "packages/atode_mcp", "apps/web"],
        )

    def test_gh92_ac11_a_change_outside_every_member_runs_none(self) -> None:
        self.assertEqual(self.select(["docs/specs/x.md", "scripts/release.py", "apps/mobile/lib/main.dart"]), [])
        self.assertEqual(self.select([]), [])

    def test_gh92_ac11_a_prefix_is_not_a_member(self) -> None:
        self.assertEqual(self.select(["packages/atode_core_extra/lib/a.dart", "e2e_notes.md"]), [])

    def test_gh92_ac11_main_prints_what_it_runs_and_skips(self) -> None:
        ran: list[str] = []

        def fake_run(member: str, command: list[str], directory: Path, limit: int, **kwargs: object) -> bool:
            ran.append(member)
            return True

        out = io.StringIO()
        with mock.patch.object(runner, "ROOT", self.root), mock.patch.object(
            runner, "install_signal_handlers"
        ), mock.patch.object(runner, "run_member", side_effect=fake_run), mock.patch.object(
            runner, "changed_paths", return_value=["packages/atode_mcp/lib/a.dart"]
        ), mock.patch.dict(os.environ, {"ATODE_DART_TEST_ALL": "", "CI": ""}), redirect_stdout(out), redirect_stderr(
            io.StringIO()
        ):
            code = runner.main()
        self.assertEqual(code, 0)
        self.assertEqual(ran, ["packages/atode_mcp"])
        text = out.getvalue()
        self.assertIn("Dart test selection (GH-92)", text)
        self.assertIn("running packages/atode_mcp", text)
        self.assertIn("skipped packages/atode_core, packages/atode_sync", text)

    def test_gh92_ac12_a_shared_file_runs_every_member(self) -> None:
        for path in (
            "pubspec.yaml",
            "pubspec.lock",
            "packages/atode_core/dart_test.yaml",
            "apps/web/analysis_options.yaml",
            "analysis_options.yaml",
            "mise.toml",
            "mise.lock",
            "scripts/dart_test_all.py",
        ):
            with self.subTest(path=path):
                selected, reason = runner.select_members(self.members, self.dependencies, ["docs/a.md", path])
                self.assertEqual(selected, self.members)
                self.assertIn(path, reason)

    def test_gh92_ac13_the_environment_can_ask_for_every_member(self) -> None:
        for environment in ({"ATODE_DART_TEST_ALL": "1"}, {"CI": "true"}):
            with self.subTest(environment=environment):
                selected, reason = runner.selection(
                    self.root, self.members, environment, changed=lambda root: ["docs/a.md"]
                )
                self.assertEqual(selected, self.members)
                self.assertIn(next(iter(environment)), reason)
        selected, _ = runner.selection(self.root, self.members, {}, changed=lambda root: ["docs/a.md"])
        self.assertEqual(selected, [])

    def test_gh92_ac13_the_workflows_ask_for_every_member(self) -> None:
        for name in ("ci.yml", "release.yml", "main-verify.yml"):
            with self.subTest(workflow=name):
                text = (ROOT / ".github" / "workflows" / name).read_text(encoding="utf-8")
                self.assertRegex(text, r'(?m)^env:\n(?:  .*\n)*  ATODE_DART_TEST_ALL: "1"\n')

    def test_gh92_ac14_an_unknown_change_runs_every_member(self) -> None:
        selected, reason = runner.selection(self.root, self.members, {}, changed=lambda root: None)
        self.assertEqual(selected, self.members)
        self.assertIn("not known", reason)

    def test_gh92_ac14_changed_paths_joins_the_branch_and_the_work_tree(self) -> None:
        calls: list[list[str]] = []
        answers = {
            "diff --no-renames --name-only origin/main...HEAD": "packages/atode_core/lib/a.dart\n",
            "diff --no-renames --name-only HEAD": "apps/web/lib/b.dart\npackages/atode_core/lib/a.dart\n",
            "ls-files --others --exclude-standard": "e2e/test/new_test.dart\n",
        }

        def git(args: list[str]) -> str:
            calls.append(args)
            return answers[" ".join(args)]

        self.assertEqual(
            runner.changed_paths(self.root, git=git),
            ["apps/web/lib/b.dart", "e2e/test/new_test.dart", "packages/atode_core/lib/a.dart"],
        )
        self.assertEqual(len(calls), 3)

    def test_gh92_ac14_a_git_failure_gives_an_unknown_change(self) -> None:
        def broken(args: list[str]) -> str:
            raise subprocess.CalledProcessError(128, ["git", *args])

        def missing(args: list[str]) -> str:
            raise OSError("no git")

        self.assertIsNone(runner.changed_paths(self.root, git=broken))
        self.assertIsNone(runner.changed_paths(self.root, git=missing))

    def test_gh92_ac14_git_runs_without_the_git_variables_of_a_hook(self) -> None:
        seen: dict[str, object] = {}

        def fake(args: list[str], **kwargs: object) -> subprocess.CompletedProcess[str]:
            seen.update(kwargs)
            seen["args"] = args
            return subprocess.CompletedProcess(args, 0, "", "")

        with mock.patch.object(runner.subprocess, "run", side_effect=fake), mock.patch.dict(
            os.environ, {"GIT_DIR": "/elsewhere/.git", "GIT_INDEX_FILE": "/elsewhere/index"}
        ):
            runner.git_output(self.root, ["status"])
        environment = seen["env"]
        assert isinstance(environment, dict)
        self.assertFalse([k for k in environment if k.startswith("GIT_")])
        self.assertEqual(seen["args"][:3], ["git", "-C", str(self.root)])

    def test_gh92_ac15_an_outside_input_runs_its_member(self) -> None:
        self.assertEqual(runner.OUTSIDE_INPUTS["e2e"], ("docs/screenshots/", "README.md"))
        self.assertEqual(self.select(["README.md"]), ["e2e"])
        self.assertEqual(self.select(["docs/screenshots/a.png"]), ["e2e"])
        self.assertEqual(self.select(["packages/atode_core/README.md"]), [
            "packages/atode_core", "packages/atode_sync", "packages/atode_client", "packages/atode_mcp", "apps/web",
        ])

    def test_gh134_ac6_a_new_navigation_iteration_runs_the_extension_tests(self) -> None:
        members = runner.workspace_members((ROOT / "pubspec.yaml").read_text(encoding="utf-8"))
        dependencies = runner.member_dependencies(ROOT, members)
        selected, _ = runner.select_members(members, dependencies, ["design/iterations/navigation/surface.json"])
        self.assertIn("apps/chrome_extension", selected)

    def test_gh143_a_new_navigation_iteration_runs_the_web_tests(self) -> None:
        members = runner.workspace_members((ROOT / "pubspec.yaml").read_text(encoding="utf-8"))
        dependencies = runner.member_dependencies(ROOT, members)
        selected, _ = runner.select_members(members, dependencies, ["design/iterations/navigation/surface.json"])
        self.assertIn("apps/web", selected)

    def test_gh92_ac15_a_test_that_reads_the_root_needs_listed_outside_inputs(self) -> None:
        members = runner.workspace_members((ROOT / "pubspec.yaml").read_text(encoding="utf-8"))
        readers = []
        for member in members:
            for test in (ROOT / member / "test").rglob("*.dart") if (ROOT / member / "test").is_dir() else []:
                text = test.read_text(encoding="utf-8")
                if "Directory.current.path, '..'" in text or "Directory.current.parent" in text:
                    readers.append(member)
        self.assertIn("e2e", readers)
        for member in readers:
            with self.subTest(member=member):
                self.assertIn(member, runner.OUTSIDE_INPUTS)

    def test_gh92_ac16_the_real_workspace_has_a_full_dependency_map(self) -> None:
        members = runner.workspace_members((ROOT / "pubspec.yaml").read_text(encoding="utf-8"))
        dependencies = runner.member_dependencies(ROOT, members)
        self.assertEqual(set(dependencies), set(members))
        self.assertIn("packages/atode_core", dependencies["packages/atode_server"])
        selected, _ = runner.select_members(members, dependencies, ["packages/atode_core/lib/atode_core.dart"])
        self.assertEqual(set(selected), set(members) - {"apps/admin"})


class FakePostgres:
    """Records the docker exec arguments and serves a database list."""

    def __init__(self, databases: list[str]) -> None:
        self.databases = list(databases)
        self.calls: list[list[str]] = []

    def __call__(self, args: list[str]) -> str:
        self.calls.append(args)
        if args[0] == "psql":
            return "".join(f"{name}\n" for name in self.databases)
        if args[0] == "createdb":
            self.databases.append(args[-1])
        if args[0] == "dropdb" and args[-1] in self.databases:
            self.databases.remove(args[-1])
        return ""


class RunDatabaseTest(unittest.TestCase):
    def test_gh23_ac1_name_has_the_pid_and_8_hex_characters(self) -> None:
        name = runner.run_database_name(4242)
        self.assertRegex(name, r"^atode_test_4242_[0-9a-f]{8}$")
        self.assertNotEqual(name, runner.run_database_name(4242))

    def test_gh23_ac1_creates_a_new_database_and_yields_its_name(self) -> None:
        postgres = FakePostgres(["postgres", "atode_test"])
        with runner.run_database(postgres, pid=7, alive=lambda pid: True) as name:
            self.assertRegex(name, r"^atode_test_7_[0-9a-f]{8}$")
            self.assertIn(["createdb", "--username", "postgres", name], postgres.calls)
            self.assertIn(name, postgres.databases)

    def test_gh23_ac3_drops_both_databases_after_the_run(self) -> None:
        postgres = FakePostgres([])
        with runner.run_database(postgres, pid=7, alive=lambda pid: True) as name:
            pass
        drops = [call[-1] for call in postgres.calls if call[0] == "dropdb"]
        self.assertEqual(drops, [name, f"{name}_migration"])
        self.assertTrue(all("--force" in call for call in postgres.calls if call[0] == "dropdb"))
        self.assertNotIn(name, postgres.databases)

    def test_gh23_ac3_drops_the_databases_when_the_run_raises(self) -> None:
        postgres = FakePostgres([])
        with self.assertRaises(SystemExit):
            with runner.run_database(postgres, pid=7, alive=lambda pid: True) as name:
                raise SystemExit(143)
        self.assertNotIn(name, postgres.databases)
        self.assertIn(["dropdb", "--username", "postgres", "--if-exists", "--force", f"{name}_migration"], postgres.calls)

    def test_gh23_ac4_drops_only_stale_run_databases_first(self) -> None:
        names = [
            "postgres",
            "atode",
            "atode_test",
            "atode_test_migration",
            "atode_e2e",
            "atode_test_100_0123abcd",
            "atode_test_100_0123abcd_migration",
            "atode_test_200_89abcdef",
            "atode_test_200_89abcdef_migration",
            "atode_test_300_xyz",
        ]
        self.assertEqual(
            runner.stale_databases(names, alive=lambda pid: pid == 200),
            ["atode_test_100_0123abcd", "atode_test_100_0123abcd_migration"],
        )
        postgres = FakePostgres(names)
        with runner.run_database(postgres, pid=7, alive=lambda pid: pid == 200):
            first_create = next(i for i, call in enumerate(postgres.calls) if call[0] == "createdb")
            stale_drops = [call[-1] for call in postgres.calls[:first_create] if call[0] == "dropdb"]
            self.assertEqual(stale_drops, ["atode_test_100_0123abcd", "atode_test_100_0123abcd_migration"])

    def test_gh23_ac4_pid_alive(self) -> None:
        self.assertTrue(runner.pid_alive(os.getpid()))
        child = subprocess.Popen(["true"])
        child.wait()
        self.assertFalse(runner.pid_alive(child.pid))

    def test_gh23_ac2_only_the_server_gets_the_database_variable(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "pubspec.yaml").write_text(
                "workspace:\n  - packages/atode_server\n  - apps/b\n", encoding="utf-8"
            )
            for member in ["packages/atode_server", "apps/b"]:
                (root / member / "test").mkdir(parents=True)
                (root / member / "pubspec.yaml").write_text(
                    f"name: {Path(member).name}\nresolution: workspace\n", encoding="utf-8"
                )
            (root / "packages/atode_server/dart_test.yaml").write_text("platforms: [vm]\n", encoding="utf-8")
            environments: dict[str, object] = {}

            def fake_run(member: str, command: list[str], directory: Path, limit: int, **kwargs: object) -> bool:
                environments[member] = kwargs.get("environment")
                return True

            postgres = FakePostgres([])
            with mock.patch.object(runner, "ROOT", root), mock.patch.object(
                runner, "install_signal_handlers"
            ), mock.patch.object(runner, "run_member", side_effect=fake_run), mock.patch.object(
                runner, "docker_postgres", postgres
            ), redirect_stdout(io.StringIO()):
                self.assertEqual(runner.main(), 0)
            server = environments["packages/atode_server"]
            self.assertIsInstance(server, dict)
            database = server["SERVERPOD_DATABASE_NAME"]  # type: ignore[index]
            self.assertRegex(database, r"^atode_test_[0-9]+_[0-9a-f]{8}$")
            self.assertEqual(server["PATH"], os.environ["PATH"])  # type: ignore[index]
            self.assertIsNone(environments["apps/b"])
            self.assertNotIn(database, postgres.databases)

    def test_gh23_run_member_passes_the_environment(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            command = ["sh", "-c", 'test "$SERVERPOD_DATABASE_NAME" = atode_test_1_00000000']
            environment = {**os.environ, "SERVERPOD_DATABASE_NAME": "atode_test_1_00000000"}
            self.assertTrue(runner.run_member("x", command, Path(directory), 10, environment=environment))
            self.assertFalse(runner.run_member("x", command, Path(directory), 10))


class MigrationTestDatabaseTest(unittest.TestCase):
    def test_gh23_ac5_migration_test_derives_its_database(self) -> None:
        text = (ROOT / "packages/atode_server/test/integration/migration_test.dart").read_text(encoding="utf-8")
        self.assertIn("Platform.environment['SERVERPOD_DATABASE_NAME'] ?? 'atode_test'", text)
        self.assertIn("'${_runDatabase}_migration'", text)
        self.assertIn("_endpoint('postgres')", text)
        self.assertNotIn("atode_migration_test", text)

    def test_gh23_ac6_plain_runs_keep_atode_test(self) -> None:
        text = (ROOT / "packages/atode_server/config/test.yaml").read_text(encoding="utf-8")
        self.assertRegex(text, r"(?m)^  name: atode_test$")


if __name__ == "__main__":
    unittest.main()
