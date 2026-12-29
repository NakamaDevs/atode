"""The signing steps of scripts/mobile-testflight.sh (GH21-AC19, AC20).

A fake xcodebuild records its arguments, so no test calls Apple, needs a key,
or makes a certificate. The entitlement checks sign small test bundles ad hoc
with the real codesign, so they run only on macOS.
"""

from __future__ import annotations

import os
import plistlib
import shutil
import subprocess
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCRIPT = ROOT / "scripts" / "mobile-testflight.sh"
GROUP = {"com.apple.security.application-groups": ["group.com.nakamadevs.atode"]}
DOMAIN = {"com.apple.developer.associated-domains": ["webcredentials:atode.nakamadevs.com"]}


def clean_env() -> dict[str, str]:
    dropped = ("GIT_", "GITHUB_", "ASC_", "ATODE_")
    return {k: v for k, v in os.environ.items() if not k.startswith(dropped)}


class ArchiveTest(unittest.TestCase):
    def test_gh21_ac19_the_archive_step_cannot_make_a_certificate(self) -> None:
        with tempfile.TemporaryDirectory() as folder:
            tools = Path(folder, "bin")
            tools.mkdir()
            calls = Path(folder, "calls.txt")
            # The archive fails, so the script stops after its first call.
            for name, body in {"mise": "exit 0", "xcodebuild": f'printf "%s\\n" "$@" >>"{calls}"\nexit 65'}.items():
                Path(tools, name).write_text(f"#!/bin/sh\n{body}\n", encoding="utf-8")
                Path(tools, name).chmod(0o755)
            key = Path(folder, "AuthKey.p8")
            key.write_text("not a key\n", encoding="utf-8")
            env = {**clean_env(), "PATH": f"{tools}{os.pathsep}{os.environ['PATH']}", "ASC_KEY_PATH": str(key),
                   "ASC_KEY_ID": "KEYID12345", "ASC_ISSUER_ID": "issuer-not-real", "ATODE_IOS_TEAM": "SZP43QR59Q",
                   "GITHUB_RUN_NUMBER": "98", "GITHUB_RUN_ATTEMPT": "1"}
            result = subprocess.run(["sh", str(SCRIPT)], cwd=ROOT, env=env, capture_output=True, text=True)
            self.assertEqual(result.returncode, 65, result.stdout + result.stderr)
            arguments = calls.read_text(encoding="utf-8").splitlines()
        self.assertIn("archive", arguments)
        self.assertNotIn("-allowProvisioningUpdates", arguments)
        self.assertEqual([a for a in arguments if a.startswith("-authenticationKey")], [])
        # With entitlements, Xcode refuses an ad hoc signature that has no
        # profile, so Xcode does not sign and the script signs.
        self.assertIn("CODE_SIGNING_ALLOWED=NO", arguments)

    def test_gh21_ac19_the_archive_is_signed_before_the_check_and_the_export(self) -> None:
        text = SCRIPT.read_text(encoding="utf-8")
        self.assertLess(text.index("archive -quiet"), text.index("\nsign_archive\n"))
        self.assertLess(text.index("\nsign_archive\n"), text.index("\ncheck_archive\n"))
        lane = (ROOT / "fastlane" / "Fastfile").read_text(encoding="utf-8")
        steps = [lane.index(step) for step in ("ios_signed_archive(work, version, build)\n    ipa", "ipa = build_app(")]
        self.assertEqual(steps, sorted(steps))
        self.assertLess(lane.index('"sign-archive"'), lane.index('"check-archive"'))

    def test_gh21_ac20_the_exported_app_is_checked_before_the_upload(self) -> None:
        text = SCRIPT.read_text(encoding="utf-8")
        local = text.index("export_archive export")
        check = text.index("\ncheck_ipa\n")
        upload = text.index("export_archive upload")
        self.assertLess(text.index("\ncheck_archive\n"), local)
        self.assertLess(local, check)
        self.assertLess(check, upload)
        lane = (ROOT / "fastlane" / "Fastfile").read_text(encoding="utf-8")
        self.assertLess(lane.index("ipa = build_app("), lane.index('"check-ipa"'))
        self.assertLess(lane.index('"check-ipa"'), lane.index("yield ipa, version"))


@unittest.skipUnless(sys.platform == "darwin" and shutil.which("codesign"), "codesign needs macOS")
class EntitlementCheckTest(unittest.TestCase):
    def setUp(self) -> None:
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.folder = Path(folder.name)

    def bundle(self, path: Path, identifier: str, entitlements: dict) -> None:
        path.mkdir(parents=True, exist_ok=True)
        shutil.copy("/usr/bin/true", path / "main")
        (path / "Info.plist").write_bytes(plistlib.dumps(
            {"CFBundleIdentifier": identifier, "CFBundleExecutable": "main", "CFBundlePackageType": "APPL",
             "CFBundleShortVersionString": "0.9.1", "CFBundleVersion": "9801"}))
        rights = self.folder / "rights.plist"
        rights.write_bytes(plistlib.dumps(entitlements))
        subprocess.run(["codesign", "--force", "--sign", "-", "--entitlements", str(rights), str(path)],
                       check=True, capture_output=True)

    def app(self, parent: Path, app: dict, extension: dict) -> Path:
        runner = parent / "Runner.app"
        self.bundle(runner / "PlugIns" / "ShareExtension.appex", "com.nakamadevs.atode.ShareExtension", extension)
        self.bundle(runner, "com.nakamadevs.atode", app)
        return runner

    def step(self, name: str, path: Path) -> subprocess.CompletedProcess[str]:
        return subprocess.run(["sh", str(SCRIPT), name, str(path), "0.9.1", "9801"],
                              cwd=ROOT, env=clean_env(), capture_output=True, text=True)

    def ipa(self, app: dict, extension: dict) -> Path:
        runner = self.app(self.folder / "Payload", app, extension)
        path = self.folder / "Atode.ipa"
        with zipfile.ZipFile(path, "w") as archive:
            for file in sorted(runner.rglob("*")):
                archive.write(file, file.relative_to(self.folder))
        return path

    def test_gh21_ac19_the_ad_hoc_signature_has_the_entitlements(self) -> None:
        """An archive with no signature gives the export no entitlements."""
        archive = self.folder / "Atode.xcarchive"
        app = self.app(archive / "Products" / "Applications", {}, {})
        framework = app / "Frameworks" / "Flutter.framework"
        self.bundle(framework, "io.flutter.flutter", {})
        for code in (framework, app / "PlugIns" / "ShareExtension.appex", app):
            subprocess.run(["codesign", "--remove-signature", str(code)], check=True, capture_output=True)
        result = self.step("sign-archive", archive)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        for code, expected in ((app, {**GROUP, **DOMAIN}), (app / "PlugIns" / "ShareExtension.appex", GROUP)):
            rights = subprocess.run(["codesign", "-d", "--entitlements", "-", "--xml", str(code)],
                                    check=True, capture_output=True).stdout
            self.assertEqual(plistlib.loads(rights), expected)
            details = subprocess.run(["codesign", "-dvv", str(code)], capture_output=True, text=True).stderr
            self.assertIn("Signature=adhoc", details)

    def test_gh21_ac20_the_archive_needs_the_passkey_domain(self) -> None:
        archive = self.folder / "Atode.xcarchive"
        self.app(archive / "Products" / "Applications", GROUP, GROUP)
        result = self.step("check-archive", archive)
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("com.nakamadevs.atode has no webcredentials:atode.nakamadevs.com", result.stderr)

    def test_gh21_ac20_the_exported_app_needs_the_domain_and_the_group(self) -> None:
        for app, extension, message in (
            (GROUP, GROUP, "com.nakamadevs.atode has no webcredentials:atode.nakamadevs.com"),
            ({**GROUP, **DOMAIN}, {}, "com.nakamadevs.atode.ShareExtension is not signed with the App Group"),
        ):
            with self.subTest(message):
                shutil.rmtree(self.folder / "Payload", ignore_errors=True)
                result = self.step("check-ipa", self.ipa(app, extension))
                self.assertEqual(result.returncode, 1, result.stdout)
                self.assertIn(message, result.stderr)

    def test_gh21_ac20_the_exported_app_must_have_the_signature_of_the_team(self) -> None:
        """The entitlements are correct here, and the signature is ad hoc."""
        result = self.step("check-ipa", self.ipa({**GROUP, **DOMAIN}, GROUP))
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("com.nakamadevs.atode is not signed by the team SZP43QR59Q", result.stderr)


if __name__ == "__main__":
    unittest.main()
