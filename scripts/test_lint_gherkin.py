"""Check the Markdown acceptance criteria and the feature export (#58)."""

import re
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import lint_gherkin

CASE = """Scenario: M5-AC5 Save while offline
  Given the server is down
  When I save a link
  Then the link stays in my library
  And the worker queues it for sync"""
SPEC = f"""# M5 spec: sync

## Settings

```gherkin
{CASE}
```

Proof: the test named M5-AC5.
"""


class SpecTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.specs = Path(directory.name) / "specs"
        self.specs.mkdir()
        self.path = self.specs / "m5-sync.md"
        self.path.write_text(SPEC, encoding="utf-8")

    def check(self, markdown):
        self.path.write_text(markdown, encoding="utf-8")
        return lint_gherkin.collect(self.specs)

    def test_export_one_feature_per_spec_without_prose_or_examples(self):
        second = CASE.replace("offline", "signed out").replace(
            "the server is down", "I signed out"
        )
        third = CASE.replace("M5-AC5", "M5-AC6a")
        markdown = SPEC.replace(CASE, f"{CASE}\n\n{second}")
        markdown += f"\n```gherkin\n{third}\n```\n\n````md\n{SPEC}````\n"
        features, ids = self.check(markdown)
        self.assertEqual(ids, {"M5-AC5", "M5-AC6a"})
        self.assertEqual(list(features), [Path("m5-sync.feature")])
        self.assertEqual(
            features[Path("m5-sync.feature")],
            "Feature: M5 spec: sync\n\n"
            + "\n\n".join(
                "  " + case.replace("\n", "\n  ") for case in (CASE, second, third)
            )
            + "\n",
        )

    def test_bad_step_points_to_the_markdown_line(self):
        with self.assertRaisesRegex(ValueError, "m5-sync.md:8: .*When"):
            self.check(SPEC.replace("  When I save a link\n", ""))

    def test_export_step_tables_and_check_column_counts(self):
        table = "\n    | state   | result |\n    | offline | queued |"
        spec = SPEC.replace(CASE, CASE + table)
        features, _ = self.check(spec)
        self.assertIn("      | offline | queued |", features[Path("m5-sync.feature")])
        for row in (
            "    | offline |",
            "  | offline | queued |",
            "    | offline | queued",
        ):
            with self.subTest(row=row), self.assertRaises(ValueError):
                self.check(spec.replace("    | offline | queued |", row))

    def test_reject_a_scenario_hidden_by_a_wrong_language(self):
        with self.assertRaisesRegex(ValueError, "gherkin"):
            self.check(SPEC + f"\n```gherkn\n{CASE.replace('AC5', 'AC6')}\n```\n")

    def test_reject_invalid_scenarios(self):
        for invalid in (
            CASE.replace("Scenario:", "Scenario"),
            CASE.replace("M5-AC5 ", ""),
            CASE.replace(" Save while offline", ""),
            CASE.replace("  Given", " Given"),
            CASE.replace("Given", "And"),
            CASE.replace("When", "Then"),
            CASE.replace("  Then", "    Then"),
            CASE.replace("  Then", "\tThen"),
            CASE.replace("Then", "And"),
            CASE.replace("When I save a link", "When"),
            CASE.replace("  And", "  and"),
            CASE + " ",
            CASE + "\n  When I save again",
            CASE + "\nProof: a test",
            CASE + "\n\n" + CASE,
            CASE + "\n\n" + CASE.replace("AC5", "AC6"),
        ):
            with self.subTest(invalid=invalid), self.assertRaises(ValueError):
                self.check(SPEC.replace(CASE, invalid))

    def test_reject_missing_or_broken_blocks_and_legacy_criteria(self):
        for invalid in (
            "# A spec\n",
            SPEC.replace(CASE, ""),
            SPEC.replace("```gherkin", "```Gherkin"),
            SPEC.split("\n```\n")[0],
            SPEC + "\n**M5-AC6.** Given a link\n",
            SPEC + "\n- **AC1** A link\n",
            SPEC + "\nScenario: M5-AC6 A link\n",
        ):
            with self.subTest(invalid=invalid), self.assertRaises(ValueError):
                self.check(invalid)

    def test_reject_repeated_ids_across_blocks_and_files(self):
        with self.assertRaisesRegex(ValueError, "M5-AC5"):
            self.check(SPEC + f"\n```gherkin\n{CASE}\n```\n")
        (self.specs / "other.md").write_text(SPEC, encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "M5-AC5"):
            self.check(SPEC)

    def test_empty_directory_is_an_error(self):
        self.path.unlink()
        with self.assertRaises(ValueError):
            lint_gherkin.collect(self.specs)


class MigrationTest(unittest.TestCase):
    def test_dart_and_python_references_have_matching_criteria(self):
        # Dart titles use GH43-AC1. Python test methods use test_gh43_ac1_...
        _, ids = lint_gherkin.collect(lint_gherkin.ROOT / "docs/specs")
        references = re.compile(
            r"(?<![a-z0-9])((?:GH|M|V)\d+|REL)[_-]AC(\d+[a-z]?)(?![a-z0-9])",
            re.IGNORECASE,
        )
        files = subprocess.check_output(
            ["git", "ls-files", "-z", "*_test.dart", "scripts/test_*.py"],
            cwd=lint_gherkin.ROOT,
            text=True,
        )
        missing = set()
        for name in files.split("\0"):
            if not name or name == "scripts/test_lint_gherkin.py":
                continue
            text = (lint_gherkin.ROOT / name).read_text(encoding="utf-8")
            for prefix, number in references.findall(text):
                key = f"{prefix.upper()}-AC{number.lower()}"
                if key not in ids:
                    missing.add(f"{name} refers to a missing criterion {key}")
        self.assertFalse(missing, "\n".join(sorted(missing)))

    def test_all_pre_gherkin_ids_still_have_scenarios(self):
        # Preserve the IDs referenced by tests and release evidence at #58.
        # Future specs and new criteria can extend this set freely.
        milestones = [24, 13, 15, 15, 11, 7, 12, 22, 24, 19, 21]
        issues = {
            4: 5,
            6: 7,
            13: 22,
            17: 8,
            18: 6,
            23: 7,
            28: 12,
            29: 19,
            30: 19,
            31: 15,
            33: 7,
            34: 19,
            35: 10,
            36: 10,
            37: 7,
            38: 14,
            39: 46,
            40: 21,
            43: 4,
            46: 18,
            48: 14,
            50: 7,
            53: 47,
            54: 45,
            55: 23,
        }
        counts = {"V2": 18, "REL": 18}
        counts.update({f"M{i}": n for i, n in enumerate(milestones, 1)})
        counts.update({f"GH{i}": n for i, n in issues.items()})
        required = {
            f"{prefix}-AC{i}" for prefix, n in counts.items() for i in range(1, n + 1)
        }
        # GH34-AC20 to GH34-AC22 were withdrawn before the conversion.
        required.update({"GH30-AC14a", "GH30-AC14b", "GH34-AC23"})
        _, ids = lint_gherkin.collect(lint_gherkin.ROOT / "docs/specs")
        self.assertSetEqual(required - ids, set())


if __name__ == "__main__":
    unittest.main()
