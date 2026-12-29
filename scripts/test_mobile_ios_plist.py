"""The encryption answer in the Info.plist of the iOS app (GH21-AC12).

    python -m unittest scripts/test_mobile_ios_plist.py
"""

from __future__ import annotations

import plistlib
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
IOS = ROOT / "apps" / "mobile" / "ios"


class EncryptionAnswerTest(unittest.TestCase):
    def test_the_app_states_no_non_exempt_encryption(self) -> None:
        """GH21-AC12: the owner's answer of 2026-12-14. A change of this
        value is the owner's decision (docs/mobile-export-compliance.md)."""
        with (IOS / "Runner" / "Info.plist").open("rb") as file:
            plist = plistlib.load(file)
        self.assertIs(plist.get("ITSAppUsesNonExemptEncryption"), False)

    def test_the_local_network_exception_stays_the_only_one(self) -> None:
        """URLSession applies App Transport Security. The sync E2E uses a
        local http server, and no other exception is permitted."""
        with (IOS / "Runner" / "Info.plist").open("rb") as file:
            plist = plistlib.load(file)
        self.assertEqual(plist.get("NSAppTransportSecurity"), {"NSAllowsLocalNetworking": True})


class SignedArchiveInventoryTest(unittest.TestCase):
    def test_the_release_prints_the_inventory_before_the_upload(self) -> None:
        """GH21-AC18: the job log has the crypto inventory of the signed
        archive, and the upload does not start without the URLSession
        client in the app."""
        text = (ROOT / "scripts" / "mobile-testflight.sh").read_text(encoding="utf-8")
        inventory = text.index('scripts/mobile-ios-crypto-inventory.sh "$archive"')
        guard = text.index("package:cupertino_http/src/cupertino_client.dart")
        self.assertLess(text.index("check_archive() {"), inventory)
        self.assertLess(inventory, guard)
        self.assertLess(guard, text.index("\n}\n", inventory))
        # The call, after the archive and before the upload.
        call = text.index("\ncheck_archive\n")
        self.assertLess(text.index("archive -quiet"), call)
        self.assertLess(call, text.index("xcodebuild -exportArchive"))

    def test_gh157_ac3_the_lane_checks_the_archive_before_the_upload(self) -> None:
        text = (ROOT / "fastlane" / "Fastfile").read_text(encoding="utf-8")
        check = text.index('"check-archive"')
        # The check is in ios_signed_archive, which the lane calls before the
        # export and the upload.
        self.assertLess(text.index("def ios_signed_archive("), check)
        self.assertLess(check, text.index("def ios_release("))
        call = text.index("ios_signed_archive(work, version, build)\n    ipa = build_app(")
        self.assertLess(call, text.index("yield ipa, version"))


if __name__ == "__main__":
    unittest.main()
