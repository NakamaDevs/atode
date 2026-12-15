"""Tests for scripts/schema-deployed.sh (GH51-AC26). Run with
`mise run scripts:test`.

The script runs with a fake `ssh` that records the SQL it gets and prints
the rows of FAKE_ROWS, as psql prints them.
"""

from __future__ import annotations

import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
NEWEST = (
    (ROOT / "packages" / "atode_server" / "migrations" / "migration_registry.txt")
    .read_text(encoding="utf-8")
    .split()[-1]
)

FAKE_SSH = r"""#!/bin/sh
{ echo "ssh $*"; cat; echo "--"; } >>"$FAKE_LOG"
[ -z "${FAKE_SSH_FAIL-}" ] || exit 1
printf '%s\n' "$FAKE_ROWS"
"""

GOOD = [
    f"migration {NEWEST}",
    "table backup_report",
    "table oauth_client",
    "column client.oauthClientId text",
    "column link.customAttributes jsonb",
    'index CREATE INDEX link_custom_attributes_idx ON public.link USING gin ("customAttributes" jsonb_path_ops)',
    'index CREATE INDEX link_account_saved_at_idx ON public.link USING btree ("accountId", "savedAt")',
]


class SchemaDeployedTest(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.tmp)
        self.bin = self.tmp / "bin"
        self.bin.mkdir()
        ssh = self.bin / "ssh"
        ssh.write_text(FAKE_SSH, encoding="utf-8")
        ssh.chmod(0o755)
        self.evidence = self.tmp / "evidence"
        self.log = self.tmp / "log"
        self.log.write_text("", encoding="utf-8")

    def run_check(self, rows: list[str], **more: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [str(ROOT / "scripts" / "schema-deployed.sh")],
            capture_output=True,
            text=True,
            cwd=ROOT,
            env={
                "PATH": f"{self.bin}:/usr/bin:/bin",
                "HOME": str(self.tmp),
                "ATODE_EVIDENCE_DIR": str(self.evidence),
                "FAKE_LOG": str(self.log),
                "FAKE_ROWS": "\n".join(rows),
                **more,
            },
            check=False,
        )

    def test_GH51_AC26_a_good_database_passes(self) -> None:
        result = self.run_check(GOOD)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        for line in (
            f"PASS the database is at the migration {NEWEST}",
            "PASS the table backup_report exists",
            "PASS the table oauth_client exists",
            "PASS the column client.oauthClientId exists",
            "PASS the column link.customAttributes is jsonb",
            "PASS the index link_custom_attributes_idx is a GIN index with jsonb_path_ops",
            "PASS the index link_account_saved_at_idx is on accountId and savedAt",
            "Schema check passed.",
        ):
            self.assertIn(line, result.stdout)
        saved = (self.evidence / "schema-deployed-output.txt").read_text(encoding="utf-8")
        self.assertEqual(saved, result.stdout)

    def test_GH51_AC26_the_sql_only_reads(self) -> None:
        self.run_check(GOOD)
        sql = self.log.read_text(encoding="utf-8")
        self.assertIn("ssh atode-hdd.exe.xyz", sql)
        self.assertIn("BEGIN TRANSACTION READ ONLY;", sql)
        for word in ("INSERT", "UPDATE ", "DELETE", "ALTER", "DROP", "CREATE TABLE"):
            self.assertNotIn(word, sql)
        # The check reads the schema, not a row of a person.
        for table in ("FROM link", "FROM account", "FROM client", "FROM api_token"):
            self.assertNotIn(table, sql)

    def test_GH51_AC26_each_missing_part_fails(self) -> None:
        names = (
            "the database is not at the migration",
            "the table backup_report does not exist",
            "the table oauth_client does not exist",
            "the column client.oauthClientId does not exist",
            "the column link.customAttributes is not jsonb",
            "the index link_custom_attributes_idx is not a GIN index with jsonb_path_ops",
            "the index link_account_saved_at_idx is not on accountId and savedAt",
        )
        for index, name in enumerate(names):
            with self.subTest(name):
                rows = GOOD[:index] + GOOD[index + 1 :]
                result = self.run_check(rows)
                self.assertEqual(result.returncode, 1)
                self.assertIn(f"FAIL {name}", result.stdout)
                self.assertIn("Schema check FAILED.", result.stdout)

    def test_GH51_AC26_an_older_migration_fails(self) -> None:
        result = self.run_check(["migration 20261215001801185-backup-reports"] + GOOD[1:])
        self.assertEqual(result.returncode, 1)
        self.assertIn("FAIL the database is not at the migration", result.stdout)

    def test_GH51_AC26_a_btree_index_fails(self) -> None:
        rows = GOOD[:5] + ['index CREATE INDEX link_custom_attributes_idx ON public.link USING btree ("customAttributes")'] + GOOD[6:]
        result = self.run_check(rows)
        self.assertEqual(result.returncode, 1)
        self.assertIn("FAIL the index link_custom_attributes_idx is not a GIN index", result.stdout)

    def test_GH51_AC26_a_failed_ssh_fails(self) -> None:
        result = self.run_check(GOOD, FAKE_SSH_FAIL="1")
        self.assertEqual(result.returncode, 1)
        self.assertIn("FAIL the schema query did not run", result.stdout)

    def test_GH51_AC26_the_task_runs_the_script(self) -> None:
        import tomllib

        tasks = tomllib.loads((ROOT / "mise.toml").read_text(encoding="utf-8"))["tasks"]
        self.assertEqual(tasks["schema:deployed"]["run"], "scripts/schema-deployed.sh")


if __name__ == "__main__":
    unittest.main()
