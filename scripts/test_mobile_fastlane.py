"""Tests of the Fastlane Play lanes (GH67-AC3, AC4).

The Ruby tests of fastlane/lib/atode_play.rb need only Ruby. The lane test
runs the real `android internal` lane with no credentials, so it needs the
Fastlane gems in apps/mobile/android/vendor/bundle; without them it is
skipped and says so. No test reads a credential or calls Play.
"""

from __future__ import annotations

import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ANDROID = ROOT / "apps" / "mobile" / "android"


def clean_env(home: Path) -> dict[str, str]:
    env = {k: v for k, v in os.environ.items() if not k.startswith(("GIT_", "ATODE_", "FASTLANE_", "SUPPLY_"))}
    env["HOME"] = str(home)
    env["FASTLANE_OPT_OUT_USAGE"] = "YES"
    env["FASTLANE_SKIP_UPDATE_CHECK"] = "1"
    return env


class FastlaneTest(unittest.TestCase):
    def setUp(self) -> None:
        self.home = Path(tempfile.mkdtemp()).resolve()
        self.addCleanup(shutil.rmtree, self.home, True)

    @unittest.skipUnless(shutil.which("ruby"), "Ruby is not installed")
    def test_gh67_ac3_ac4_the_ruby_tests_pass(self) -> None:
        result = subprocess.run(
            ["ruby", "-Ifastlane/lib", "fastlane/test/atode_play_test.rb"],
            cwd=ANDROID,
            env=clean_env(self.home),
            capture_output=True,
            text=True,
        )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn(" 0 failures, 0 errors", result.stdout)

    def test_gh67_ac4_the_fastlane_files_hold_no_credential(self) -> None:
        for name in ("fastlane/Appfile", "fastlane/Fastfile", "Gemfile"):
            text = (ANDROID / name).read_text(encoding="utf-8")
            with self.subTest(name):
                self.assertNotIn("BEGIN PRIVATE KEY", text)
                self.assertNotRegex(text, r'json_key_(file|data)\s*\(?\s*"')
                self.assertNotRegex(text, r"(?i)password\s*[:=]\s*\"")
        appfile = (ANDROID / "fastlane/Appfile").read_text(encoding="utf-8")
        self.assertIn('package_name("com.nakamadevs.atode")', appfile)

    def test_gh67_ac4_the_gems_are_pinned_and_locked(self) -> None:
        gemfile = (ANDROID / "Gemfile").read_text(encoding="utf-8")
        self.assertRegex(gemfile, r'gem "fastlane", "\d+\.\d+\.\d+"')
        self.assertIn("fastlane (", (ANDROID / "Gemfile.lock").read_text(encoding="utf-8"))
        ignore = (ANDROID / ".gitignore").read_text(encoding="utf-8")
        self.assertIn("/vendor/bundle/", ignore)

    @unittest.skipUnless((ANDROID / "vendor" / "bundle").is_dir(), "the Fastlane gems are not installed")
    def test_gh67_ac3_the_internal_lane_stops_before_the_build_without_credentials(self) -> None:
        env = clean_env(self.home)
        env["ATODE_PLAY_JSON_KEY_FILE"] = str(self.home / "missing.json")
        result = subprocess.run(
            ["bundle", "exec", "fastlane", "android", "internal"],
            cwd=ANDROID,
            env=env,
            capture_output=True,
            text=True,
            timeout=300,
        )
        out = result.stdout + result.stderr
        self.assertNotEqual(result.returncode, 0, out)
        self.assertIn("ATODE_PLAY_JSON_KEY_FILE names no file", out)
        self.assertIn("Set ATODE_ANDROID_KEYSTORE", out)
        self.assertNotIn("mobile-bundle.sh", out)
        self.assertNotIn("missing.json", out)


if __name__ == "__main__":
    unittest.main()
