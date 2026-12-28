"""Tests of scripts/release-credentials.sh (GH158-AC4, GH67-AC5). Each value
is a fake, and each folder is temporary."""

from __future__ import annotations

import base64
import os
import stat
import subprocess
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parent / "release-credentials.sh"
FAKE = base64.b64encode(b"not a real key file\x00\xff" * 9).decode()
SECRETS = {
    "macos": {
        "APPLE_DEVELOPER_ID_P12": FAKE,
        "APPLE_DEVELOPER_ID_P12_PASSWORD": "fake-value-1",
        "APP_STORE_CONNECT_KEY_P8": "fake-value-2\nsecond line",
        "APP_STORE_CONNECT_KEY_ID": "fake-value-3",
        "APP_STORE_CONNECT_ISSUER_ID": "fake-value-4",
    },
    "android": {
        "ANDROID_UPLOAD_KEYSTORE_P12": FAKE,
        "ANDROID_UPLOAD_KEYSTORE_PASSWORD": "fake-value-5",
        "PLAY_SERVICE_ACCOUNT_JSON": '{"fake": "a\\nb"}',
    },
}
FILES = {
    "macos": {"ATODE_DEVELOPER_ID_P12": "developer-id.p12", "ASC_KEY_PATH": "AuthKey.p8"},
    "android": {"ATODE_ANDROID_KEYSTORE": "upload.p12", "ATODE_PLAY_JSON_KEY_FILE": "play.json"},
}


class ReleaseCredentialsTest(unittest.TestCase):
    def setUp(self) -> None:
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.temp = Path(folder.name).resolve()
        self.github_env = self.temp / "github-env"
        self.github_env.touch()

    def run_script(self, *args: str, **env: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            ["sh", str(SCRIPT), *args], capture_output=True, text=True,
            env={"PATH": os.environ["PATH"], "RUNNER_TEMP": str(self.temp), "GITHUB_ENV": str(self.github_env), **env})

    def given(self) -> dict[str, str]:
        return dict(line.split("=", 1) for line in self.github_env.read_text().splitlines())

    def test_gh158_ac4_gh67_ac5_one_line_names_every_missing_secret(self) -> None:
        for kind, secrets in SECRETS.items():
            with self.subTest(kind):
                result = self.run_script("check", kind)
                self.assertEqual(result.returncode, 1)
                self.assertEqual(result.stderr, "")
                self.assertEqual(result.stdout.count("\n"), 1)
                self.assertTrue(result.stdout.startswith(f"::error::Missing repository secrets: {', '.join(secrets)}."))
                last = list(secrets)[-1]
                result = self.run_script("write", kind, **{**secrets, last: ""})
                self.assertEqual(result.returncode, 1)
                self.assertIn(f"secrets: {last}.", result.stdout)
                self.assertNotIn("fake", result.stdout)
                self.assertEqual(self.given(), {})
                self.assertEqual(self.run_script("check", kind, **secrets).returncode, 0)

    def test_gh158_ac4_gh67_ac5_write_then_delete_leaves_nothing(self) -> None:
        for kind, secrets in SECRETS.items():
            with self.subTest(kind):
                self.github_env.write_text("")
                result = self.run_script("write", kind, **secrets)
                self.assertEqual((result.returncode, result.stdout, result.stderr), (0, "", ""))
                given = self.given()
                folder = Path(given["ATODE_CREDENTIALS_DIR"])
                self.assertEqual(given["TMPDIR"], str(folder))
                self.assertEqual(stat.S_IMODE(folder.stat().st_mode), 0o700)
                for variable, name in FILES[kind].items():
                    self.assertEqual(given[variable], str(folder / name))
                    self.assertEqual(stat.S_IMODE((folder / name).stat().st_mode), 0o600)
                key = folder / next(iter(FILES[kind].values()))
                self.assertEqual(key.read_bytes(), base64.b64decode(FAKE))
                self.assertNotIn("fake", self.github_env.read_text())
                result = self.run_script("delete", ATODE_CREDENTIALS_DIR=str(folder))
                self.assertEqual((result.returncode, result.stdout), (0, ""))
                self.assertFalse(folder.exists())
                self.assertEqual(self.given()["TMPDIR"], str(self.temp))

    def test_gh158_ac4_a_secret_that_is_not_base64_is_named(self) -> None:
        result = self.run_script("write", "macos", **{**SECRETS["macos"], "APPLE_DEVELOPER_ID_P12": "@@@@"})
        self.assertEqual((result.returncode, result.stdout), (1, "::error::APPLE_DEVELOPER_ID_P12 is not base64.\n"))

    def test_gh158_ac4_delete_takes_only_its_own_folder(self) -> None:
        other = self.temp / "other"
        other.mkdir()
        self.assertEqual(self.run_script("delete", ATODE_CREDENTIALS_DIR=str(other)).returncode, 1)
        self.assertTrue(other.is_dir())
        self.assertEqual(self.run_script("delete").returncode, 0)


if __name__ == "__main__":
    unittest.main()
