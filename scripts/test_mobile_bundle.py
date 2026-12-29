"""Tests of scripts/mobile-bundle.sh (GH67-AC2).

A fake `mise` stands in for `flutter build appbundle`, and a fake
`keytool` prints a certificate fingerprint. No keystore is read.
"""

from __future__ import annotations

import os
import shutil
import stat
import subprocess
import tempfile
import unittest
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCRIPT = ROOT / "scripts" / "mobile-bundle.sh"
UPLOAD = "46:36:AB:C9:01:A8:76:AE:91:5D:93:28:A8:C2:1F:8A:88:79:72:5C:7A:B2:53:F5:64:A7:7B:2E:01:83:B8:4A"
OTHER = "00:" * 31 + "00"

FAKE_MISE = """#!/bin/sh
echo "$PWD $*" >> "$FAKE_LOG"
mkdir -p build/app/outputs/bundle/release
cp "$FAKE_AAB" build/app/outputs/bundle/release/app-release.aab
"""

FAKE_KEYTOOL = """#!/bin/sh
echo "keytool $*" >> "$FAKE_LOG"
echo "Signer #1:"
echo "Certificate fingerprints:"
echo "	 SHA256: $FAKE_FINGERPRINT"
"""


def clean_env(tmp: Path) -> dict[str, str]:
    env = {k: v for k, v in os.environ.items() if not k.startswith(("GIT_", "ATODE_"))}
    env["HOME"] = str(tmp / "home")
    return env


class MobileBundleTest(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = Path(tempfile.mkdtemp()).resolve()
        self.addCleanup(shutil.rmtree, self.tmp, True)
        (self.tmp / "home").mkdir()
        self.repo = (self.tmp / "repo").resolve()
        (self.repo / "scripts").mkdir(parents=True)
        (self.repo / "apps" / "mobile").mkdir(parents=True)
        for script in (SCRIPT, SCRIPT.parent / "check_app_link.py"):
            shutil.copy(script, self.repo / "scripts" / script.name)
        (self.repo / "apps" / "mobile" / "pubspec.yaml").write_text("name: atode_mobile\nversion: 0.7.4\n")
        subprocess.run(["git", "init", "-q", str(self.repo)], env=clean_env(self.tmp), check=True)
        self.bin = self.tmp / "bin"
        self.bin.mkdir()
        for name, body in {"mise": FAKE_MISE, "keytool": FAKE_KEYTOOL}.items():
            path = self.bin / name
            path.write_text(body)
            path.chmod(path.stat().st_mode | stat.S_IEXEC)
        self.log = self.tmp / "calls.log"
        self.keystore = self.tmp / "upload.p12"
        self.keystore.write_text("not a real keystore\n")

    def bundle(self, host: str) -> str:
        """The path of a bundle whose manifest names [host]."""
        path = self.tmp / f"{host}.aab"
        with zipfile.ZipFile(path, "w") as archive:
            archive.writestr("base/manifest/AndroidManifest.xml", host)
        return str(path)

    def run_bundle(self, **extra: str) -> subprocess.CompletedProcess[str]:
        env = clean_env(self.tmp)
        env["PATH"] = f"{self.bin}{os.pathsep}{env['PATH']}"
        env["FAKE_LOG"] = str(self.log)
        env["FAKE_FINGERPRINT"] = UPLOAD
        env["FAKE_AAB"] = self.bundle("atode.nakamadevs.com")
        env["ATODE_ANDROID_KEYSTORE"] = str(self.keystore)
        env["ATODE_ANDROID_KEYSTORE_PASSWORD"] = "test-password-not-real"
        env.update(extra)
        env = {k: v for k, v in env.items() if v != "<unset>"}
        return subprocess.run(
            ["sh", "scripts/mobile-bundle.sh"], cwd=self.repo, env=env, capture_output=True, text=True
        )

    def calls(self) -> str:
        return self.log.read_text() if self.log.exists() else ""

    def test_gh67_ac2_builds_a_signed_bundle_with_the_version_code(self) -> None:
        result = self.run_bundle()
        self.assertEqual(result.returncode, 0, result.stderr)
        out = self.repo / "build" / "mobile" / "atode-mobile-0.7.4.aab"
        self.assertTrue(out.is_file())
        self.assertIn("flutter build appbundle --release --build-name 0.7.4 --build-number 704", self.calls())
        # The play job starts from a fresh checkout (GH67-AC5).
        self.assertLess(self.calls().index("install --quiet http:flutter"), self.calls().index("pub get --enforce-lockfile"))
        self.assertLess(self.calls().index("pub get --enforce-lockfile"), self.calls().index("flutter build appbundle"))
        self.assertIn(f"keytool -printcert -jarfile {self.repo}/apps/mobile/build/app/outputs/bundle/release/app-release.aab", self.calls())
        self.assertIn("atode-mobile-0.7.4.aab", (self.repo / "build" / "mobile" / "SHA256SUMS.aab").read_text())

    def test_gh67_ac2_the_build_number_comes_from_the_environment(self) -> None:
        result = self.run_bundle(ATODE_ANDROID_BUILD_NUMBER="9801")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("--build-number 9801", self.calls())

    def test_gh67_ac2_a_build_number_that_is_not_a_number_stops(self) -> None:
        result = self.run_bundle(ATODE_ANDROID_BUILD_NUMBER="98a")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("ATODE_ANDROID_BUILD_NUMBER", result.stderr)
        self.assertEqual(self.calls(), "")

    def test_gh67_ac2_no_keystore_stops_before_the_build(self) -> None:
        for name, value in {
            "no keystore": {"ATODE_ANDROID_KEYSTORE": "<unset>"},
            "missing file": {"ATODE_ANDROID_KEYSTORE": str(self.tmp / "nope.p12")},
            "no password": {"ATODE_ANDROID_KEYSTORE_PASSWORD": "<unset>"},
        }.items():
            with self.subTest(name):
                result = self.run_bundle(**value)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("ATODE_ANDROID_KEYSTORE", result.stderr)
                self.assertEqual(self.calls(), "")

    def test_gh67_ac2_another_certificate_stops_and_keeps_no_bundle(self) -> None:
        result = self.run_bundle(FAKE_FINGERPRINT=OTHER)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("not the upload key", result.stderr)
        self.assertFalse((self.repo / "build" / "mobile" / "atode-mobile-0.7.4.aab").exists())

    def test_gh22_a_bundle_with_a_local_app_link_stops_and_is_not_kept(self) -> None:
        result = self.run_bundle(FAKE_AAB=self.bundle("127.0.0.1"))
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("127.0.0.1", result.stderr)
        self.assertFalse((self.repo / "build" / "mobile" / "atode-mobile-0.7.4.aab").exists())
        self.assertFalse((self.repo / "apps/mobile/build/app/outputs/bundle/release/app-release.aab").exists())

    def test_gh67_ac2_the_password_is_not_printed(self) -> None:
        for extra in ({}, {"FAKE_FINGERPRINT": OTHER}):
            result = self.run_bundle(**extra)
            self.assertNotIn("test-password-not-real", result.stdout + result.stderr + self.calls())


if __name__ == "__main__":
    unittest.main()
