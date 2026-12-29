"""Tests for scripts/testflight.py (#21, GH21-AC4, AC5, AC7).

The token test makes its own EC P-256 key with openssl in a temporary
folder. No App Store Connect key and no network are used.
"""

from __future__ import annotations

import base64
import json
import plistlib
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import testflight  # noqa: E402


def unb64(part: str) -> bytes:
    return base64.urlsafe_b64decode(part + "=" * (-len(part) % 4))


class BuildNumberTest(unittest.TestCase):
    def test_gh21_ac4_run_number_times_100_plus_attempt(self) -> None:
        self.assertEqual(testflight.build_number("152", "1"), 15201)
        self.assertEqual(testflight.build_number("152", "3"), 15203)

    def test_gh21_ac4_a_later_run_or_attempt_is_larger(self) -> None:
        self.assertGreater(testflight.build_number("152", "2"), testflight.build_number("152", "1"))
        self.assertGreater(testflight.build_number("153", "1"), testflight.build_number("152", "99"))

    def test_gh21_ac4_bad_input_stops(self) -> None:
        for run, attempt in (("", "1"), ("x", "1"), ("152", "0"), ("152", "100"), ("0", "1")):
            with self.subTest(run=run, attempt=attempt):
                with self.assertRaises(ValueError):
                    testflight.build_number(run, attempt)


class ExportOptionsTest(unittest.TestCase):
    def test_gh21_ac5_internal_testing_upload_with_the_team(self) -> None:
        options = plistlib.loads(testflight.export_options("SZP43QR59Q"))
        self.assertEqual(options["method"], "app-store-connect")
        self.assertEqual(options["destination"], "upload")
        self.assertIs(options["testFlightInternalTestingOnly"], True)
        self.assertEqual(options["teamID"], "SZP43QR59Q")
        self.assertEqual(options["signingStyle"], "automatic")
        self.assertIs(options["manageAppVersionAndBuildNumber"], False)

    def test_gh21_ac20_the_local_export_differs_only_in_the_destination(self) -> None:
        upload = plistlib.loads(testflight.export_options("SZP43QR59Q"))
        local = plistlib.loads(testflight.export_options("SZP43QR59Q", "export"))
        self.assertEqual(local, {**upload, "destination": "export"})


class XcodeProjectTest(unittest.TestCase):
    def test_gh21_ac1_the_app_and_the_extension_have_the_team(self) -> None:
        project = (Path(__file__).resolve().parents[1] / "apps/mobile/ios/Runner.xcodeproj/project.pbxproj").read_text(
            encoding="utf-8"
        )
        # Debug, Profile and Release of the Runner and ShareExtension targets.
        for entitlements in ("Runner/Runner.entitlements", "ShareExtension/ShareExtension.entitlements"):
            with self.subTest(entitlements):
                blocks = [b for b in project.split("buildSettings = {")[1:] if f"CODE_SIGN_ENTITLEMENTS = {entitlements};" in b]
                self.assertEqual(len(blocks), 3)
                for block in blocks:
                    self.assertIn("DEVELOPMENT_TEAM = SZP43QR59Q;", block.split("};")[0])


    def test_gh22_the_app_has_the_passkey_domain_only(self) -> None:
        ios = Path(__file__).resolve().parents[1] / "apps/mobile/ios"
        with (ios / "Runner/Runner.entitlements").open("rb") as file:
            runner = plistlib.load(file)
        self.assertEqual(runner["com.apple.developer.associated-domains"], ["webcredentials:atode.nakamadevs.com"])
        self.assertEqual(runner["com.apple.security.application-groups"], ["group.com.nakamadevs.atode"])
        # The Share Extension signs nobody in.
        with (ios / "ShareExtension/ShareExtension.entitlements").open("rb") as file:
            self.assertNotIn("com.apple.developer.associated-domains", plistlib.load(file))

@unittest.skipIf(shutil.which("openssl") is None, "openssl is not on PATH")
class TokenTest(unittest.TestCase):
    def setUp(self) -> None:
        self.dir = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.dir)
        self.key = self.dir / "test-key.p8"
        subprocess.run(
            ["openssl", "genpkey", "-algorithm", "EC", "-pkeyopt", "ec_paramgen_curve:P-256", "-out", str(self.key)],
            check=True, capture_output=True,
        )
        self.public = self.dir / "test-key.pub"
        subprocess.run(["openssl", "pkey", "-in", str(self.key), "-pubout", "-out", str(self.public)],
                       check=True, capture_output=True)

    def test_gh21_ac7_header_and_claims(self) -> None:
        token = testflight.make_token(self.key, "TESTKEYID1", "test-issuer", now=1_800_000_000)
        header, claims, _ = token.split(".")
        self.assertEqual(json.loads(unb64(header)), {"alg": "ES256", "kid": "TESTKEYID1", "typ": "JWT"})
        self.assertEqual(
            json.loads(unb64(claims)),
            {"iss": "test-issuer", "iat": 1_800_000_000, "exp": 1_800_000_000 + 1200, "aud": "appstoreconnect-v1"},
        )

    def test_gh21_ac7_the_signature_is_raw_and_verifies(self) -> None:
        token = testflight.make_token(self.key, "TESTKEYID1", "test-issuer", now=1_800_000_000)
        header, claims, signature = token.split(".")
        raw = unb64(signature)
        self.assertEqual(len(raw), 64)
        der = self.dir / "sig.der"
        der.write_bytes(testflight.raw_to_der(raw))
        result = subprocess.run(
            ["openssl", "dgst", "-sha256", "-verify", str(self.public), "-signature", str(der)],
            input=f"{header}.{claims}".encode(), capture_output=True,
        )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_gh21_ac7_der_and_raw_round_trip(self) -> None:
        for raw in (bytes(range(64)), b"\x80" + b"\x01" * 31 + b"\x00" * 31 + b"\x7f", b"\x00\x00\x05" + b"\xff" * 61):
            with self.subTest(raw=raw[:4].hex()):
                self.assertEqual(testflight.der_to_raw(testflight.raw_to_der(raw)), raw)


if __name__ == "__main__":
    unittest.main()
