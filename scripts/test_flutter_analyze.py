"""Tests that verify analyzes the Flutter apps (GH-71).

The root `dart analyze` skips the Flutter apps. So a change in a shared
interface broke the desktop tests on main, and only the release found it.
`mise run verify` must analyze the desktop and the mobile app.
"""

from __future__ import annotations

import tomllib
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCRIPT = ROOT / "scripts" / "flutter-analyze.sh"


def tasks() -> dict:
    return tomllib.loads((ROOT / "mise.toml").read_text(encoding="utf-8"))["tasks"]


class FlutterAnalyzeTest(unittest.TestCase):
    def test_verify_runs_the_flutter_analysis(self) -> None:
        self.assertIn("mise run flutter:analyze", tasks()["verify"]["run"])

    def test_the_task_runs_the_script(self) -> None:
        self.assertEqual(tasks()["flutter:analyze"]["run"], "scripts/flutter-analyze.sh")

    def test_the_script_analyzes_each_app_with_its_own_pin(self) -> None:
        text = SCRIPT.read_text(encoding="utf-8")
        for app in ("apps/desktop", "apps/mobile"):
            self.assertIn(app, text)
            self.assertTrue((ROOT / app / "mise.toml").is_file(), app)
        for line in (
            "pub get --enforce-lockfile",
            "analyze --fatal-infos",
            "mise install --quiet http:flutter",
        ):
            self.assertIn(line, text)
        self.assertNotIn("flutter test", text, "verify stays fast: no app tests")

    def test_the_script_runs_inside_a_git_hook(self) -> None:
        # The pre-push hook sets GIT_DIR. Flutter then reads its version
        # from this repository and pub get fails.
        text = SCRIPT.read_text(encoding="utf-8")
        self.assertIn("unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE", text)


if __name__ == "__main__":
    unittest.main()
