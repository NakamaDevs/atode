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

# The files that each web build copies to fonts/ (GH65-AC2).
THEME_FONTS = ["Inter-Regular.ttf", "Inter-Medium.ttf", "Inter-SemiBold.ttf", "OFL.txt"]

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
printf '%s' "${FAKE_DART_JS:-main();}" >"$out"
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
        # GH-65: the shared stylesheet and the Inter files of #60.
        shutil.copy(ROOT / "scripts" / "web-theme-copy.sh", self.repo / "scripts" / "web-theme-copy.sh")
        shutil.copy(ROOT / "scripts" / "dart-packages-check.sh", self.repo / "scripts" / "dart-packages-check.sh")
        self.packages = self.repo / ".dart_tool" / "package_config.json"
        self.packages.parent.mkdir()
        self.packages.write_text("{}\n")
        theme = self.repo / "packages" / "atode_web_theme"
        theme.mkdir(parents=True)
        (theme / "atode.css").write_text(":root {}\n")
        self.fonts = self.repo / "packages" / "atode_theme" / "fonts"
        self.fonts.mkdir(parents=True)
        for name in [*THEME_FONTS, "Inter-Bold.ttf", "Inter-Italic.ttf"]:
            (self.fonts / name).write_bytes(name.encode())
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

    def run_script(self, *args: str, **extra: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            ["sh", f"scripts/{self.script_name}", *args],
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

    def test_a_worktree_with_no_resolved_packages_is_refused(self) -> None:
        # Dart looks in the parent folders, so a worktree inside the main
        # checkout would use the packages of that checkout.
        self.packages.unlink()
        result = self.run_script()
        self.assertEqual(result.returncode, 1)
        self.assertIn("mise run dart:get", result.stderr)
        self.assertFalse(self.log.exists())
        self.assertFalse((self.repo / "build").exists())

    def test_M10_AC15_the_output_holds_only_the_app_files(self) -> None:
        stale = self.repo / "build" / self.app
        stale.mkdir(parents=True)
        (stale / "old.dart").write_text("stale")
        result = self.run_script()
        self.assertEqual(result.returncode, 0, result.stderr)
        files = sorted(p.name for p in (self.repo / "build" / self.app).iterdir())
        self.assertEqual(files, ["atode.css", "fonts", "index.html", "main.dart.js", "styles.css"])

    def test_GH65_AC2_the_output_holds_the_theme_and_inter(self) -> None:
        result = self.run_script()
        self.assertEqual(result.returncode, 0, result.stderr)
        out = self.repo / "build" / self.app
        self.assertEqual((out / "atode.css").read_text(), ":root {}\n")
        self.assertEqual(sorted(p.name for p in (out / "fonts").iterdir()), sorted(THEME_FONTS))
        for name in THEME_FONTS:
            self.assertEqual((out / "fonts" / name).read_bytes(), (self.fonts / name).read_bytes(), name)

    def test_GH65_AC2_a_missing_font_fails_the_build(self) -> None:
        (self.fonts / "Inter-Medium.ttf").unlink()
        result = self.run_script()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Inter-Medium.ttf", result.stderr)

    def test_M10_AC15_ATODE_WEB_OUT_names_the_output(self) -> None:
        result = self.run_script(**{self.out_variable: f"context/{self.app}"})
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertTrue((self.repo / "context" / self.app / "index.html").is_file())

    def test_M10_AC15_a_failed_compile_fails_the_build(self) -> None:
        result = self.run_script(FAKE_DART_FAILS="1")
        self.assertNotEqual(result.returncode, 0)

    # GH-36: the dev build of the web app reports errors to sentry local.
    # The admin app has no dev build, so these tests run for the web app only.
    def web_only(self) -> None:
        if self.script_name != "web-build.sh":
            self.skipTest("the dev build is for the web app only")

    def test_GH36_AC5_the_dev_build_passes_the_defines(self) -> None:
        self.web_only()
        result = self.run_script("--dev", ATODE_SENTRY_LOCAL_PORT="9100")
        self.assertEqual(result.returncode, 0, result.stderr)
        call = self.log.read_text()
        self.assertIn("-DATODE_SENTRY_LOCAL=true", call)
        self.assertIn("-DATODE_SENTRY_LOCAL_PORT=9100", call)
        self.assertTrue((self.repo / "build" / "web-dev" / "main.dart.js").is_file())
        self.assertFalse((self.repo / "build" / "web").exists())

    def test_GH36_AC5_a_bad_port_fails_the_dev_build(self) -> None:
        self.web_only()
        result = self.run_script("--dev", ATODE_SENTRY_LOCAL_PORT="80; rm -rf /")
        self.assertNotEqual(result.returncode, 0)
        self.assertFalse(self.log.exists())

    def test_GH36_AC7_the_release_build_has_no_define(self) -> None:
        self.web_only()
        result = self.run_script()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertNotIn("-D", self.log.read_text())

    def test_GH36_AC7_a_release_build_with_a_reporter_fails(self) -> None:
        self.web_only()
        for marker in ("x/api/0/envelope/", "http://atode@127.0.0.1:8969/0"):
            with self.subTest(marker=marker):
                result = self.run_script(FAKE_DART_JS=f"main();'{marker}'")
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("sentry local", result.stderr)

    def test_GH36_AC7_a_dev_build_may_hold_the_reporter(self) -> None:
        self.web_only()
        result = self.run_script("--dev", FAKE_DART_JS="main();'/api/0/envelope/'")
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_GH36_AC7_the_server_variable_does_not_make_a_dev_build(self) -> None:
        # ATODE_SENTRY_LOCAL=1 turns on the server reporter. A shell that
        # exports it must still get a checked release build, for example in
        # scripts/server-image.sh.
        self.web_only()
        result = self.run_script(
            ATODE_SENTRY_LOCAL="1",
            ATODE_WEB_OUT="context/web",
            FAKE_DART_JS="main();'/api/0/envelope/'",
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("sentry local", result.stderr)
        self.assertNotIn("-D", self.log.read_text())

    def test_GH36_AC7_a_dev_build_cannot_write_to_ATODE_WEB_OUT(self) -> None:
        self.web_only()
        result = self.run_script("--dev", ATODE_WEB_OUT="context/web")
        self.assertNotEqual(result.returncode, 0)
        self.assertFalse(self.log.exists())

    def test_GH36_an_unknown_argument_fails(self) -> None:
        self.web_only()
        result = self.run_script("--devel")
        self.assertNotEqual(result.returncode, 0)
        self.assertFalse(self.log.exists())


if __name__ == "__main__":
    unittest.main()
