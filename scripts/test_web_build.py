"""Tests for scripts/web-build.sh (M10-AC15).

A fake `dart` on PATH writes main.dart.js and the extra files that dart2js
writes, so the tests need no Dart SDK. The script runs inside a temporary
Git repository with every GIT_* variable cleared and a temporary HOME.
"""

from __future__ import annotations

import os
import shutil
import stat
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

FAKE_DART = """#!/bin/sh
echo "$*" >>"$FAKE_LOG"
out=""
while [ $# -gt 0 ]; do
  case $1 in
    --output) out=$2; shift ;;
  esac
  shift
done
[ "${FAKE_DART_FAILS:-}" = 1 ] && exit 1
printf 'main();' >"$out"
printf 'deps' >"$out.deps"
printf 'map' >"$out.map"
"""


def clean_environment(home: Path, bin_dir: Path) -> dict[str, str]:
    env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
    env["HOME"] = str(home)
    env["PATH"] = f"{bin_dir}{os.pathsep}{env.get('PATH', '')}"
    return env


class WebBuildTest(unittest.TestCase):
    # scripts/test_admin_build.py runs these tests for the admin app (#13).
    script_name = "web-build.sh"
    app = "web"
    out_variable = "ATODE_WEB_OUT"

    def setUp(self) -> None:
        self.tmp = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.tmp)
        self.repo = self.tmp / "repo"
        web = self.repo / "apps" / self.app / "web"
        web.mkdir(parents=True)
        (web / "main.dart").write_text("void main() {}\n")
        (web / "index.html").write_text("<title>Atode</title>\n")
        (web / "styles.css").write_text("body {}\n")
        (self.repo / "scripts").mkdir()
        shutil.copy(ROOT / "scripts" / self.script_name, self.repo / "scripts" / self.script_name)
        bin_dir = self.tmp / "bin"
        bin_dir.mkdir()
        dart = bin_dir / "dart"
        dart.write_text(FAKE_DART)
        dart.chmod(dart.stat().st_mode | stat.S_IEXEC)
        home = self.tmp / "home"
        home.mkdir()
        self.log = self.tmp / "dart.log"
        self.env = clean_environment(home, bin_dir) | {"FAKE_LOG": str(self.log)}
        subprocess.run(["git", "init", "-q", str(self.repo)], check=True, env=self.env)

    def run_script(self, **extra: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            ["sh", f"scripts/{self.script_name}"],
            cwd=self.repo,
            env=self.env | extra,
            capture_output=True,
            text=True,
            check=False,
        )

    def test_M10_AC15_compiles_with_O2_and_no_source_map(self) -> None:
        result = self.run_script()
        self.assertEqual(result.returncode, 0, result.stderr)
        call = self.log.read_text()
        self.assertIn("compile js -O2 --no-source-maps", call)
        self.assertIn(f"apps/{self.app}/web/main.dart", call)

    def test_M10_AC15_the_output_holds_only_the_app_files(self) -> None:
        stale = self.repo / "build" / self.app
        stale.mkdir(parents=True)
        (stale / "old.dart").write_text("stale")
        result = self.run_script()
        self.assertEqual(result.returncode, 0, result.stderr)
        files = sorted(p.name for p in (self.repo / "build" / self.app).iterdir())
        self.assertEqual(files, ["index.html", "main.dart.js", "styles.css"])

    def test_M10_AC15_ATODE_WEB_OUT_names_the_output(self) -> None:
        result = self.run_script(**{self.out_variable: f"context/{self.app}"})
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertTrue((self.repo / "context" / self.app / "index.html").is_file())

    def test_M10_AC15_a_failed_compile_fails_the_build(self) -> None:
        result = self.run_script(FAKE_DART_FAILS="1")
        self.assertNotEqual(result.returncode, 0)


if __name__ == "__main__":
    unittest.main()
