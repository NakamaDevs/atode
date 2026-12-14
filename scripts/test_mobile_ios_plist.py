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


if __name__ == "__main__":
    unittest.main()
