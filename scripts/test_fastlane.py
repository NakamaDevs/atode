"""Tests of fastlane, the release tool of the apps (GH157, GH67-AC3, AC4).

The Ruby tests of fastlane/lib need only Ruby. The lane tests run the real
lanes with no credentials, so they need the gems in fastlane/vendor/bundle;
without them they are skipped and say so. No test reads a credential or
calls Apple, Play, rubygems.org, or OSV.
"""

from __future__ import annotations

import datetime as dt
import os
import re
import shutil
import subprocess
import sys
import tempfile
import tomllib
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import fastlane as tool  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
PROJECT = ROOT / "fastlane"
INSTALLED = (PROJECT / "vendor" / "bundle").is_dir()
CREDENTIALS = {
    ("ios", "testflight_internal"): ["ASC_KEY_PATH", "ASC_KEY_ID", "ASC_ISSUER_ID"],
    ("ios", "app_store"): ["ASC_KEY_PATH", "ASC_KEY_ID", "ASC_ISSUER_ID"],
    ("android", "production_draft"): ["ATODE_PLAY_JSON_KEY_FILE", "ATODE_ANDROID_BUILD_NUMBER"],
    ("android", "internal"): ["ATODE_PLAY_JSON_KEY_FILE", "ATODE_ANDROID_KEYSTORE", "ATODE_ANDROID_KEYSTORE_PASSWORD"],
    ("mac", "developer_id"): ["ASC_KEY_PATH", "ATODE_DEVELOPER_ID_P12", "ATODE_DEVELOPER_ID_P12_PASSWORD"],
}


def clean_env() -> dict[str, str]:
    dropped = ("GIT_", "GITHUB_", "ASC_", "ATODE_", "FASTLANE_", "SUPPLY_", "APP_STORE_")
    return {k: v for k, v in os.environ.items() if not k.startswith(dropped)}


class FastlaneFilesTest(unittest.TestCase):
    @unittest.skipUnless(shutil.which("ruby"), "Ruby is not installed")
    def test_gh157_ac3_ac4_ac5_the_ruby_tests_pass(self) -> None:
        tests = sorted((PROJECT / "test").glob("*_test.rb"))
        self.assertEqual([t.name for t in tests], ["atode_apple_test.rb", "atode_play_test.rb"])
        for test in tests:
            with self.subTest(test.name):
                # From the root, so that a missing fastlane Ruby pin does not matter.
                result = subprocess.run(
                    ["ruby", "-Ifastlane/lib", str(test)], cwd=ROOT, env=clean_env(), capture_output=True, text=True)
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                self.assertIn(" 0 failures, 0 errors", result.stdout)

    def test_gh157_ac2_the_files_hold_no_credential(self) -> None:
        for path in (PROJECT / "Appfile", PROJECT / "Fastfile", PROJECT / "Gemfile", *(PROJECT / "lib").glob("*.rb")):
            text = path.read_text(encoding="utf-8")
            with self.subTest(path.name):
                self.assertNotIn("BEGIN PRIVATE KEY", text)
                self.assertNotRegex(text, r'json_key_(file|data)\s*\(?\s*"')
                self.assertNotRegex(text, r"(?i)password\s*[:=]\s*\"")

    def test_gh157_ac1_ruby_and_the_gems_are_pinned_and_locked(self) -> None:
        pin = tomllib.loads((PROJECT / "mise.toml").read_text(encoding="utf-8"))["tools"]["http:ruby"]
        lock = tomllib.loads((PROJECT / "mise.lock").read_text(encoding="utf-8"))["tools"]["http:ruby"][0]
        self.assertEqual(lock["version"], pin["version"])
        for platform in ("linux-x64", "macos-arm64"):
            self.assertRegex(pin["platforms"][platform]["checksum"], r"^sha256:[0-9a-f]{64}$")
            self.assertIn(f"/{pin['version']}/", pin["platforms"][platform]["url"])
            self.assertEqual(lock[f"platforms.{platform}"]["checksum"], pin["platforms"][platform]["checksum"])
        self.assertRegex((PROJECT / "Gemfile").read_text(encoding="utf-8"), r'gem "fastlane", "\d+\.\d+\.\d+"')
        text = (PROJECT / "Gemfile.lock").read_text(encoding="utf-8")
        locked = set(re.findall(r"^    (\S+) \(([^)]+)\)$", text, re.M))
        self.assertGreater(len(locked), 50)
        self.assertEqual(locked, set(tool.locked_gems(text)), "each locked gem needs a checksum")
        config = (PROJECT / ".bundle" / "config").read_text(encoding="utf-8")
        for line in ('BUNDLE_PATH: "vendor/bundle"', 'BUNDLE_FROZEN: "true"', 'BUNDLE_VERSION: "system"'):
            self.assertIn(line, config)
        self.assertIn("/vendor/bundle/", (PROJECT / ".gitignore").read_text(encoding="utf-8"))


    def test_gh159_ac2_nothing_calls_the_public_store_lanes(self) -> None:
        files = [ROOT / "mise.toml", *(ROOT / ".github" / "workflows").glob("*.yml"), *(ROOT / "scripts").glob("*.sh")]
        for path in files:
            with self.subTest(path.name):
                self.assertNotRegex(path.read_text(encoding="utf-8"), r"\b(ios app_store|production_draft)\b")


class FastlaneToolTest(unittest.TestCase):
    def test_gh157_ac2_redact_removes_each_credential_value(self) -> None:
        env = {"ASC_KEY_ID": "KEY1", "ASC_ISSUER_ID": "KEY1-issuer", "ATODE_ANDROID_KEYSTORE_PASSWORD": "", "HOME": "/h"}
        self.assertEqual(
            tool.redact("-id KEY1 -issuer KEY1-issuer /h\n", env), "-id <redacted> -issuer <redacted> /h\n")

    def test_gh157_ac1_a_gem_must_be_old_enough_and_unchanged(self) -> None:
        today = dt.date(2026, 12, 28)
        release = {"sha": "a", "created_at": "2026-12-21T09:00:00.000Z"}
        self.assertIsNone(tool.gem_problem("a", release, today))
        self.assertIn("6 days old", tool.gem_problem("a", {**release, "created_at": "2026-12-22T00:00:00Z"}, today))
        self.assertIn("another checksum", tool.gem_problem("b", release, today))
        self.assertIn("not on rubygems.org", tool.gem_problem("a", None, today))

    @unittest.skipUnless(INSTALLED, "the fastlane gems are not installed")
    def test_gh157_ac2_ac3_ac4_ac5_a_lane_stops_before_the_work_without_credentials(self) -> None:
        for (platform, lane), names in CREDENTIALS.items():
            with self.subTest(f"{platform} {lane}"), tempfile.TemporaryDirectory() as evidence:
                env = {**clean_env(), "ATODE_EVIDENCE_DIR": evidence}
                result = subprocess.run(
                    [sys.executable, str(ROOT / "scripts" / "fastlane.py"), "run", platform, lane],
                    env=env, capture_output=True, text=True, timeout=300)
                self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
                for name in names:
                    self.assertIn(f"Set {name}", result.stdout)
                for step in ("mobile-bundle.sh\n", "mobile-testflight.sh prepare", "create_keychain", "codesign"):
                    self.assertNotIn(step, result.stdout)
                record = Path(evidence, f"fastlane-{platform}-{lane}-output.txt").read_text(encoding="utf-8")
                self.assertEqual(record, result.stdout + "exit: 1\n")


class TestflightStepsTest(unittest.TestCase):
    def run_step(self, *args: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            ["sh", str(ROOT / "scripts" / "mobile-testflight.sh"), *args],
            cwd=ROOT, env=clean_env(), capture_output=True, text=True)

    def test_gh157_ac3_check_archive_refuses_an_archive_with_no_share_extension(self) -> None:
        with tempfile.TemporaryDirectory() as archive:
            result = self.run_step("check-archive", archive, "0.9.0", "9801")
        self.assertEqual(result.returncode, 1)
        self.assertIn("no ShareExtension.appex", result.stderr)

    def test_gh157_ac3_the_full_script_still_needs_the_key_and_refuses_an_unknown_step(self) -> None:
        result = self.run_step()
        self.assertEqual((result.returncode, result.stderr), (2, "mobile-testflight.sh: set ASC_KEY_PATH.\n"))
        self.assertEqual(self.run_step("upload").returncode, 2)


if __name__ == "__main__":
    unittest.main()
