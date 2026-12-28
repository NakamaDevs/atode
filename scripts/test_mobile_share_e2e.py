"""Tests of scripts/mobile_share_e2e.py (#169). They start no emulator."""

from __future__ import annotations

import re
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))

import mobile_share_e2e as e2e  # noqa: E402

EVENT = "12-28 14:21:11.0 3729 3729 I wm_on_create_called: [1,com.nakamadevs.atode.MainActivity,performCreate,22]\n"
OTHER = "12-28 14:21:11.0 3729 3729 I wm_on_create_called: [1,com.android.chrome.Main,performCreate,22]\n"


class ShareE2eTest(unittest.TestCase):
    def test_a_missing_row_is_lost_only_when_the_app_shows_its_list(self) -> None:
        self.assertEqual(e2e.outcome(row=True, message=True, lost=False), e2e.SAVED)
        self.assertEqual(e2e.outcome(row=True, message=False, lost=False), e2e.NO_MESSAGE)
        self.assertEqual(e2e.outcome(row=False, message=False, lost=True), e2e.LOST)
        self.assertEqual(e2e.outcome(row=False, message=False, lost=False), e2e.NOT_KNOWN)

    def test_only_the_activity_of_atode_counts_as_a_re_creation(self) -> None:
        self.assertEqual(e2e.created(EVENT + OTHER), 1)
        self.assertEqual(e2e.created(EVENT + OTHER + EVENT), 2)

    def test_the_runs_use_each_delay_two_times(self) -> None:
        self.assertEqual(sorted(e2e.plan(6)), [0.1, 0.1, 0.2, 0.2, 0.3, 0.3])

    def test_the_emulator_never_takes_a_port_in_use(self) -> None:
        self.assertEqual(e2e.free_port("emulator-5554\tdevice\n"), 5600)
        self.assertEqual(e2e.free_port("emulator-5600\tdevice\nemulator-5602\toffline\n"), 5604)

    def test_a_share_is_plain_text_on_the_test_host(self) -> None:
        command = e2e.send("Synthetic a", "https://atode-e2e.example/a")
        self.assertIn("'Synthetic a https://atode-e2e.example/a'", command)
        with self.assertRaises(ValueError):
            e2e.send("a'; reboot; '", "https://atode-e2e.example/a")

    def test_fewer_than_six_runs_are_refused(self) -> None:
        with tempfile.NamedTemporaryFile(suffix=".apk") as apk, mock.patch("sys.stderr"):
            self.assertEqual(e2e.arguments(["--apk", apk.name]).runs, 6)
            with self.assertRaises(SystemExit):
                e2e.arguments(["--apk", apk.name, "--runs", "5"])

    def test_the_old_message_check_waits_longer_than_the_app_keeps_it(self) -> None:
        source = (e2e.base.APP / "lib/src/mobile_controller.dart").read_text()
        self.assertIn("statusAge = Duration(minutes: 1)", source)
        self.assertGreater(e2e.OLD_MESSAGE_SECONDS, 60)

    def test_each_flow_exists(self) -> None:
        source = Path(e2e.__file__).read_text()
        flows = set(re.findall(r'"(share_\w+\.yaml)"', source))
        self.assertEqual(flows, {path.name for path in e2e.base.FLOWS.glob("share_*.yaml")})


if __name__ == "__main__":
    unittest.main()
