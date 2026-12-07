"""Tests for scripts/dart_test_all.py. Run with `mise run scripts:test`."""

from __future__ import annotations

import tempfile
import unittest
from pathlib import Path

import dart_test_all as runner


class WorkspaceMembersTest(unittest.TestCase):
    def test_indented_block_list(self) -> None:
        pubspec = "name: x\nworkspace:\n  - packages/a\n  # note\n  - 'apps/b'\nother: 1\n"
        self.assertEqual(runner.workspace_members(pubspec), ["packages/a", "apps/b"])

    def test_list_without_indent(self) -> None:
        # Valid YAML, and pub accepts it. It must not read as "no members".
        pubspec = "workspace:\n- packages/a\n- apps/b\n"
        self.assertEqual(runner.workspace_members(pubspec), ["packages/a", "apps/b"])

    def test_inline_empty_list(self) -> None:
        self.assertEqual(runner.workspace_members("workspace: []\n"), [])

    def test_block_with_no_entries_fails(self) -> None:
        with self.assertRaises(SystemExit):
            runner.workspace_members("workspace:\ndependencies:\n  a: 1\n")

    def test_missing_key_fails(self) -> None:
        with self.assertRaises(SystemExit):
            runner.workspace_members("name: x\n")


class UnlistedMembersTest(unittest.TestCase):
    def test_reports_workspace_packages_that_are_not_listed(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            for member, resolution in [
                ("packages/listed", "resolution: workspace\n"),
                ("packages/forgotten", "resolution: workspace\n"),
                ("apps/standalone", ""),
            ]:
                (root / member).mkdir(parents=True)
                (root / member / "pubspec.yaml").write_text(
                    f"name: {Path(member).name}\n{resolution}", encoding="utf-8"
                )
            self.assertEqual(
                runner.unlisted_members(root, ["packages/listed"]),
                ["packages/forgotten"],
            )


class TestCommandTest(unittest.TestCase):
    def test_shared_packages_run_on_vm_and_chrome(self) -> None:
        self.assertEqual(runner.test_command("packages/a"), ["dart", "test", "-p", "vm,chrome"])
        self.assertEqual(runner.test_command("apps/b"), ["dart", "test"])


if __name__ == "__main__":
    unittest.main()
