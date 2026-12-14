"""Tests that the newest server migration keeps the hand-added SQL (GH-71).

Serverpod makes a new database from the definition.sql of the newest
migration only. The customAttributes column of #41 is not in a model, so
`serverpod create-migration` leaves it out of each new definition.sql (GH-41
spec, Decision 5). The lines must be copied into each new migration by hand.
"""

from __future__ import annotations

import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MIGRATIONS = ROOT / "packages" / "atode_server" / "migrations"

# Each line that a person added by hand, and the first migration that has it.
HAND_LINES = {
    "20261214205842728-custom-attributes": [
        '"customAttributes" jsonb NOT NULL DEFAULT \'{}\'::jsonb',
        'CREATE INDEX "link_custom_attributes_idx" ON "link" USING gin '
        '("customAttributes" jsonb_path_ops);',
    ],
}


def newest() -> str:
    lines = (MIGRATIONS / "migration_registry.txt").read_text(encoding="utf-8").split()
    return lines[-1]


class MigrationHandLinesTest(unittest.TestCase):
    def test_the_newest_definition_keeps_every_hand_line(self) -> None:
        name = newest()
        text = (MIGRATIONS / name / "definition.sql").read_text(encoding="utf-8")
        for since, lines in HAND_LINES.items():
            self.assertLessEqual(since, name)
            for line in lines:
                self.assertTrue(
                    line in text,
                    f"{name}/definition.sql lost a line added by hand in {since}."
                    " Copy it from there (GH-41 spec, Decision 5).",
                )


if __name__ == "__main__":
    unittest.main()
