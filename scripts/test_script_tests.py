"""Tests for scripts/script_tests.py and the verify task list (GH-91)."""

from __future__ import annotations

import io
import re
import tempfile
import time
import unittest
from pathlib import Path

import script_tests
import tomllib

ROOT = Path(__file__).resolve().parent.parent

SLOW_MODULE = '''import time, unittest
class T(unittest.TestCase):
    def test_slow(self):
        print("{name} line 1", flush=True)
        time.sleep(1)
        print("{name} line 2", flush=True)
'''

FAILING_MODULE = '''import unittest
class T(unittest.TestCase):
    def test_fails(self):
        self.assertEqual(1, 2)
'''


def make_root(modules: dict[str, str]) -> Path:
    root = Path(tempfile.mkdtemp())
    (root / "scripts").mkdir()
    for name, body in modules.items():
        (root / "scripts" / f"{name}.py").write_text(body, encoding="utf-8")
    return root


class ScriptTestsTest(unittest.TestCase):
    def test_gh91_ac7_modules_run_in_parallel_and_print_whole(self) -> None:
        names = ["test_a", "test_b", "test_c"]
        root = make_root({name: SLOW_MODULE.format(name=name) for name in names})
        out = io.StringIO()
        start = time.monotonic()
        code = script_tests.run(root, jobs=3, out=out)
        took = time.monotonic() - start
        self.assertEqual(code, 0, out.getvalue())
        self.assertLess(took, 2.8)
        text = out.getvalue()
        for name in names:
            # The two lines of a module are next to each other: nothing of
            # another module comes between them.
            self.assertRegex(text, rf"{name} line 1\n{name} line 2\n")
            self.assertRegex(text, rf"(?m)^== {name}: passed in [0-9.]+ s$")

    def test_gh91_ac7_a_failed_module_fails_the_run_and_is_named(self) -> None:
        root = make_root({"test_good": SLOW_MODULE.format(name="good"), "test_bad": FAILING_MODULE})
        out = io.StringIO()
        self.assertEqual(script_tests.run(root, jobs=2, out=out), 1)
        self.assertRegex(out.getvalue(), r"(?m)^== test_bad: failed in [0-9.]+ s$")
        self.assertIn("Failed modules: test_bad", out.getvalue())

    def test_gh91_ac7_the_jobs_come_from_the_environment(self) -> None:
        self.assertEqual(script_tests.jobs({}), 4)
        self.assertEqual(script_tests.jobs({"ATODE_SCRIPTS_TEST_JOBS": "2"}), 2)
        for value in ["0", "-1", "x", "", "1.5"]:
            with self.subTest(value=value), self.assertRaises(SystemExit):
                script_tests.jobs({"ATODE_SCRIPTS_TEST_JOBS": value})

    def test_gh91_ac7_no_module_is_a_failure(self) -> None:
        root = make_root({})
        out = io.StringIO()
        self.assertEqual(script_tests.run(root, jobs=2, out=out), 1)
        self.assertIn("No test modules", out.getvalue())

    def test_gh91_ac7_the_task_runs_this_runner(self) -> None:
        tasks = tomllib.loads((ROOT / "mise.toml").read_text(encoding="utf-8"))["tasks"]
        self.assertEqual(tasks["scripts:test"]["run"], "python scripts/script_tests.py")


class VerifyTasksTest(unittest.TestCase):
    # The checks of verify before GH-91. A change to this list is a change
    # to the gate, and needs its own decision.
    CHECKS = {
        "governance:test", "security:secrets", "actionlint", "lint:shell", "lint:gherkin",
        "scripts:test", "release:check", "flutter:analyze", "server:db:up", "dart",
    }

    def run_list(self) -> list[str]:
        tasks = tomllib.loads((ROOT / "mise.toml").read_text(encoding="utf-8"))["tasks"]
        return tasks["verify"]["run"]

    def test_gh91_ac9_verify_runs_the_script_tests_and_the_dart_gates_at_once(self) -> None:
        self.assertIn("mise run scripts:test ::: dart", self.run_list())
        # The database is up before the Dart tests start.
        steps = self.run_list()
        self.assertLess(steps.index("mise run server:db:up"), steps.index("mise run scripts:test ::: dart"))

    def test_gh91_ac9_verify_keeps_every_check(self) -> None:
        found: set[str] = set()
        for step in self.run_list():
            if step.startswith("mise run "):
                found |= {part.strip() for part in re.split(r":::", step[len("mise run "):])}
            else:
                found.add(step)
        self.assertEqual(found, self.CHECKS)


if __name__ == "__main__":
    unittest.main()
