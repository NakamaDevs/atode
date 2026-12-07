"""Tests for scripts/acceptance_desktop.py. Run with `mise run scripts:test`."""

from __future__ import annotations

import stat
import tempfile
import unittest
from pathlib import Path

import acceptance_desktop as ad

# The shape of an agent-desktop 1.3.1 snapshot tree, cut down.
POPUP = {
    "role": "window",
    "children": [
        {"role": "statictext", "name": "Already saved.", "value": "Already saved."},
        {
            "role": "list",
            "ref_id": "@s:e1",
            "children": [
                {"role": "statictext", "name": "http://x/linked", "value": "http://x/linked"},
                {"role": "button", "name": "Mark read", "ref_id": "@s:e3"},
                {"role": "statictext", "name": "Article", "value": "Article"},
                {"role": "button", "name": "Mark read", "ref_id": "@s:e7"},
            ],
        },
    ],
}


class TreeTest(unittest.TestCase):
    def test_find_ref_returns_the_first_match_in_document_order(self) -> None:
        self.assertEqual(ad.find_ref(POPUP, "button", "Mark read"), "@s:e3")

    def test_find_ref_needs_role_and_name(self) -> None:
        self.assertIsNone(ad.find_ref(POPUP, "link", "Mark read"))
        self.assertIsNone(ad.find_ref(POPUP, "button", "Archive"))

    def test_find_ref_matches_a_name_that_starts_with_the_text(self) -> None:
        # Chrome names the toolbar button "Save to Atode\nWants access to this site".
        tree = {"role": "combobox", "name": "Save to Atode\nWants access", "ref_id": "@s:e7"}
        self.assertEqual(ad.find_ref(tree, "combobox", "Save to Atode"), "@s:e7")

    def test_find_refs_returns_all_matches(self) -> None:
        self.assertEqual(ad.find_refs(POPUP, "button", "Mark read"), ["@s:e3", "@s:e7"])

    def test_texts_lists_the_static_text_in_order(self) -> None:
        self.assertEqual(ad.texts(POPUP), ["Already saved.", "http://x/linked", "Article"])


class PopupWindowTest(unittest.TestCase):
    WINDOWS = [
        {"id": "w-1", "pid": 7, "title": "Atode desktop article", "bounds": {"width": 1100.0}},
        {"id": "w-2", "pid": 9, "title": "Google Chrome", "bounds": {"width": 374.0}},
        {"id": "w-3", "pid": 7, "title": "Google Chrome", "bounds": {"width": 374.0}},
    ]

    def test_picks_the_small_untitled_window_of_the_test_chrome(self) -> None:
        self.assertEqual(ad.popup_window(self.WINDOWS, 7), "w-3")

    def test_no_popup_window(self) -> None:
        self.assertIsNone(ad.popup_window(self.WINDOWS[:2], 7))


class RunTest(unittest.TestCase):
    def test_a_failed_call_keeps_the_secret_out_of_the_error(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            fake = Path(tmp, "agent-desktop")
            fake.write_text('#!/bin/sh\necho \'{"ok": false, "error": "stale ref"}\'\n')
            fake.chmod(fake.stat().st_mode | stat.S_IEXEC)
            run = ad.Run(str(fake), Path(tmp, "log.txt"), Path(tmp))
            with self.assertRaises(AssertionError) as caught:
                run.ad("type", "@s:e5", "the-secret-token", secret="the-secret-token")
            self.assertNotIn("the-secret-token", str(caught.exception))
            self.assertIn("stale ref", str(caught.exception))
            self.assertIn("***", str(caught.exception))


class IconShotsTest(unittest.TestCase):
    def test_m6_ac7_the_toolbar_and_menu_screenshots_are_evidence(self) -> None:
        self.assertEqual(ad.ICON_SHOTS, ("00-toolbar-icon.png", "02-context-menu.png"))
        with tempfile.TemporaryDirectory() as tmp:
            self.assertEqual(ad.missing_shots(Path(tmp)), list(ad.ICON_SHOTS))
            for name in ad.ICON_SHOTS:
                Path(tmp, name).write_bytes(b"png")
            self.assertEqual(ad.missing_shots(Path(tmp)), [])


if __name__ == "__main__":
    unittest.main()
