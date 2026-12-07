"""Tests for scripts/acceptance_desktop_sync.py. Run with `mise run scripts:test`."""

from __future__ import annotations

import json
import tempfile
import unittest
from pathlib import Path

import acceptance_desktop_sync as ads

OPTIONS = {
    "role": "window",
    "children": [
        {"role": "statictext", "name": "Server URL", "value": "Server URL"},
        {"role": "textfield", "name": "Server URL", "ref_id": "@s:e4"},
        {"role": "securetextfield", "name": "API token", "ref_id": "@s:e5"},
        {"role": "button", "name": "Save", "ref_id": "@s:e6"},
    ],
}


class FieldTest(unittest.TestCase):
    def test_finds_a_text_field_by_its_label(self) -> None:
        self.assertEqual(ads.find_field(OPTIONS, "Server URL"), "@s:e4")

    def test_finds_a_password_field_by_its_label(self) -> None:
        self.assertEqual(ads.find_field(OPTIONS, "API token"), "@s:e5")

    def test_ignores_other_roles(self) -> None:
        self.assertIsNone(ads.find_field(OPTIONS, "Save"))


class StateFileTest(unittest.TestCase):
    def test_reads_json_from_the_state_dir(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            Path(tmp, "server-links.json").write_text(json.dumps(["http://x/article"]))
            self.assertEqual(ads.read_state(Path(tmp), "server-links.json", []), ["http://x/article"])

    def test_missing_or_broken_file_gives_the_default(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            Path(tmp, "broken.json").write_text("{")
            self.assertEqual(ads.read_state(Path(tmp), "broken.json", []), [])
            self.assertEqual(ads.read_state(Path(tmp), "missing.json", {}), {})


if __name__ == "__main__":
    unittest.main()
