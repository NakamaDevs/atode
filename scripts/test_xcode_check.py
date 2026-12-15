"""Tests for scripts/xcode_check.py (#68, GH68-AC3 to AC5).

The tests give fake command output and a fixed date. They run no Xcode.
"""

from __future__ import annotations

import datetime as dt
import io
import sys
import unittest
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import xcode_check  # noqa: E402

TODAY = dt.date(2026, 12, 15)
PIN = {"ATODE_XCODE_VERSION": "27.2", "ATODE_XCODE_BUILD": "27B52"}


def fake(version: str = "Xcode 27.2\nBuild version 27B52\n", ios: str = "27.2", macos: str = "27.2"):
    answers = {
        ("xcodebuild", "-version"): version,
        ("xcrun", "--sdk", "iphoneos", "--show-sdk-version"): ios,
        ("xcrun", "--sdk", "macosx", "--show-sdk-version"): macos,
    }
    return lambda command: answers[tuple(command)]


def check(env: dict[str, str], run=None) -> tuple[int, str, str]:
    out, err = io.StringIO(), io.StringIO()
    with redirect_stdout(out), redirect_stderr(err):
        code = xcode_check.main(env, run or fake(), TODAY)
    return code, out.getvalue(), err.getvalue()


GOOD = {**PIN, "ImageOS": "xcode27", "ImageVersion": "20261123.0387.2"}


class XcodeCheckTest(unittest.TestCase):
    def test_gh68_ac5_the_pinned_toolchain_passes_and_prints_one_line(self) -> None:
        code, out, err = check(GOOD)
        self.assertEqual(code, 0, err)
        self.assertEqual(
            out.strip(),
            "Xcode 27.2 (27B52), iOS SDK 27.2, macOS SDK 27.2, image xcode27 20261123.0387.2",
        )

    def test_gh68_ac3_an_other_xcode_version_stops_the_job(self) -> None:
        code, _, err = check(GOOD, fake(version="Xcode 26.6\nBuild version 17F113\n"))
        self.assertEqual(code, 1)
        self.assertIn("Xcode 26.6 (17F113)", err)
        self.assertIn("27.2 (27B52)", err)

    def test_gh68_ac3_an_other_build_of_the_version_stops_the_job(self) -> None:
        code, _, err = check(GOOD, fake(version="Xcode 27.2\nBuild version 27B48\n"))
        self.assertEqual(code, 1)
        self.assertIn("27B48", err)

    def test_gh68_ac3_an_old_ios_sdk_stops_the_job(self) -> None:
        code, _, err = check(GOOD, fake(ios="26.5"))
        self.assertEqual(code, 1)
        self.assertIn("iOS SDK 26.5", err)

    def test_gh68_ac3_an_old_macos_sdk_stops_the_job(self) -> None:
        code, _, err = check(GOOD, fake(macos="26.4"))
        self.assertEqual(code, 1)
        self.assertIn("macOS SDK 26.4", err)

    def test_gh68_ac3_an_sdk_that_is_not_a_version_stops_the_job(self) -> None:
        code, _, err = check(GOOD, fake(ios="unknown"))
        self.assertEqual(code, 1)
        self.assertIn("iOS SDK unknown", err)

    def test_gh68_ac3_a_missing_pin_stops_the_job(self) -> None:
        code, _, err = check({"ImageVersion": "20261123.0387.2"})
        self.assertEqual(code, 1)
        self.assertIn("ATODE_XCODE_VERSION", err)

    def test_gh68_ac4_an_image_of_6_days_stops_the_job(self) -> None:
        code, _, err = check({**GOOD, "ImageVersion": "20261209.0100.1"})
        self.assertEqual(code, 1)
        self.assertIn("20261209.0100.1", err)

    def test_gh68_ac4_an_image_of_7_days_passes(self) -> None:
        code, _, err = check({**GOOD, "ImageVersion": "20261208.0100.1"})
        self.assertEqual(code, 0, err)

    def test_gh68_ac4_no_image_version_stops_the_job(self) -> None:
        env = dict(GOOD)
        del env["ImageVersion"]
        code, _, err = check(env)
        self.assertEqual(code, 1)
        self.assertIn("ImageVersion", err)

    def test_gh68_ac4_an_image_version_with_no_date_stops_the_job(self) -> None:
        code, _, err = check({**GOOD, "ImageVersion": "latest"})
        self.assertEqual(code, 1)
        self.assertIn("latest", err)


if __name__ == "__main__":
    unittest.main()
