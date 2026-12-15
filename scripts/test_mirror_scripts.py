"""Tests for the GH-86 mirror scripts. Run with `mise run scripts:test`.

deploy/mirror/*.sh run in the Postgres containers. Here they run in a
temporary directory with fake `psql`, `pg_isready`, `pg_basebackup`, and
`gosu` commands that log their arguments and their standard input. The
local E2E (`mise run e2e:mirror`) runs them against real containers.
"""

from __future__ import annotations

import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

from test_deploy_scripts import Box, RELEASE

ROOT = Path(__file__).resolve().parent.parent
MIRROR = ROOT / "deploy" / "mirror"
PASSWORD = "synthetic-replica-password-0123456789"

FAKES = {
    # Logs each call and its standard input. Answers the queries of
    # promote.sh and status.sh from FAKE_* values; pg_promote() writes the
    # promoted file, so later recovery checks say false.
    "psql": r"""#!/bin/sh
input=$(cat)
printf 'psql %s\n%s\n' "$*" "$input" >>"$FAKE_LOG"
query="$* $input"
case "$query" in
  *pg_promote*) touch "$FAKE_DIR/promoted"; echo t ;;
  *pg_last_xact_replay_timestamp*) echo "2026-12-15 10:00:00+00" ;;
  *pg_last_wal_replay_lsn*)
    if [ -e "$FAKE_DIR/replay-checks" ]; then n=$(cat "$FAKE_DIR/replay-checks"); else n=0; fi
    echo $((n + 1)) >"$FAKE_DIR/replay-checks"
    if [ "$n" -ge "${FAKE_REPLAYED_AFTER:-0}" ]; then echo t; else echo f; fi ;;
  *pg_is_in_recovery*)
    if [ -e "$FAKE_DIR/promoted" ]; then echo f; else echo "${FAKE_IN_RECOVERY:-t}"; fi ;;
esac
exit "${FAKE_PSQL_EXIT:-0}"
""",
    # 0: the server accepts connections. 2: no answer.
    "pg_isready": r"""#!/bin/sh
echo "pg_isready $*" >>"$FAKE_LOG"
exit "${FAKE_MAIN_READY:-2}"
""",
    "pg_basebackup": r"""#!/bin/sh
echo "pg_basebackup $* [password set: ${PGPASSWORD:+yes}]" >>"$FAKE_LOG"
[ "${FAKE_BASEBACKUP_FAILS:-0}" = 1 ] && { echo "pg_basebackup: error: connection failed" >&2; exit 1; }
while [ $# -gt 0 ]; do
  case $1 in -D|--pgdata) dir=$2; shift ;; esac
  shift
done
mkdir -p "$dir"
echo 19 >"$dir/PG_VERSION"
touch "$dir/standby.signal"
""",
    "gosu": r"""#!/bin/sh
echo "gosu $*" >>"$FAKE_LOG"
shift
exec "$@"
""",
    "postgres-entrypoint": r"""#!/bin/sh
echo "entrypoint $*" >>"$FAKE_LOG"
""",
}


class Fakes:
    def __init__(self) -> None:
        self.tmp = Path(tempfile.mkdtemp())
        self.bin = self.tmp / "bin"
        self.bin.mkdir()
        self.log = self.tmp / "calls.log"
        self.log.touch()
        self.pgdata = self.tmp / "pgdata"
        for name, body in FAKES.items():
            path = self.bin / name
            path.write_text(body, encoding="utf-8")
            path.chmod(0o755)
        self.env = {
            "PATH": f"{self.bin}:/usr/bin:/bin",
            "HOME": str(self.tmp),
            "FAKE_LOG": str(self.log),
            "FAKE_DIR": str(self.tmp),
            "PGDATA": str(self.pgdata),
            "POSTGRES_USER": "atode",
            "POSTGRES_DB": "atode",
        }

    def run(self, script: str, *args: str, **env: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            ["sh", "-s", "--", *args],
            stdin=(MIRROR / script).open(encoding="utf-8"),
            env={**self.env, **env},
            capture_output=True, text=True, check=False, timeout=60,
        )

    def calls(self) -> str:
        return self.log.read_text(encoding="utf-8")

    def close(self) -> None:
        shutil.rmtree(self.tmp, ignore_errors=True)


class MainSetupTest(unittest.TestCase):
    def setUp(self) -> None:
        self.fakes = Fakes()
        self.addCleanup(self.fakes.close)
        self.fakes.pgdata.mkdir()
        self.hba = self.fakes.pgdata / "pg_hba.conf"
        self.hba.write_text("host all all all scram-sha-256\n", encoding="utf-8")

    def setup(self, address: str, **env: str) -> subprocess.CompletedProcess[str]:
        return self.fakes.run(
            "main-setup.sh", address, ATODE_REPLICA_PASSWORD=PASSWORD, **env
        )

    def replication_lines(self) -> list[str]:
        return [
            line for line in self.hba.read_text(encoding="utf-8").splitlines()
            if " replication " in line
        ]

    def test_GH86_AC5_makes_the_role_the_slot_and_one_hba_line(self) -> None:
        result = self.setup("100.64.0.7")
        self.assertEqual(result.returncode, 0, result.stderr)
        calls = self.fakes.calls()
        self.assertIn("\\getenv replica_password ATODE_REPLICA_PASSWORD", calls)
        self.assertIn("atode_replica", calls)
        self.assertIn("LOGIN REPLICATION", calls)
        self.assertIn("NOSUPERUSER NOCREATEDB NOCREATEROLE", calls)
        self.assertIn("pg_create_physical_replication_slot('atode_mirror')", calls)
        self.assertIn("ALTER SYSTEM SET max_slot_wal_keep_size = '4GB'", calls)
        self.assertIn("pg_reload_conf()", calls)
        self.assertIn("--username atode --dbname atode", calls)
        self.assertEqual(
            self.replication_lines(),
            ["host replication atode_replica 100.64.0.7/32 scram-sha-256"],
        )

    def test_GH86_AC5_never_shows_the_password(self) -> None:
        result = self.setup("100.64.0.7")
        self.assertEqual(result.returncode, 0, result.stderr)
        for text in (self.fakes.calls(), result.stdout, result.stderr):
            self.assertNotIn(PASSWORD, text)

    def test_GH86_AC5_a_second_run_adds_no_line(self) -> None:
        self.assertEqual(self.setup("100.64.0.7").returncode, 0)
        self.assertEqual(self.setup("100.64.0.7").returncode, 0)
        self.assertEqual(len(self.replication_lines()), 1)
        self.assertIn("WHERE NOT EXISTS", self.fakes.calls())

    def test_GH86_AC5_an_IPv6_address_gets_128_and_the_size_can_change(self) -> None:
        result = self.setup("fd7a:115c:a1e0::7", ATODE_MIRROR_WAL_KEEP="8GB")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(
            self.replication_lines(),
            ["host replication atode_replica fd7a:115c:a1e0::7/128 scram-sha-256"],
        )
        self.assertIn("max_slot_wal_keep_size = '8GB'", self.fakes.calls())

    def test_GH86_AC6_refuses_a_wide_address_or_a_name(self) -> None:
        for address in ("0.0.0.0/0", "100.64.0.0/10", "mirror.tailnet", "", "1.2.3", "::/0", "1.2.3.4;"):
            result = self.setup(address)
            self.assertNotEqual(result.returncode, 0, address)
        self.assertEqual(self.replication_lines(), [])
        self.assertEqual(self.fakes.calls(), "")

    def test_GH86_AC6_refuses_a_bad_size_or_no_password(self) -> None:
        self.assertNotEqual(self.setup("100.64.0.7", ATODE_MIRROR_WAL_KEEP="4GB'; DROP").returncode, 0)
        result = self.fakes.run("main-setup.sh", "100.64.0.7")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("ATODE_REPLICA_PASSWORD", result.stderr)
        self.assertEqual(self.fakes.calls(), "")


class StandbyEntrypointTest(unittest.TestCase):
    def setUp(self) -> None:
        self.fakes = Fakes()
        self.addCleanup(self.fakes.close)

    def start(self, **env: str) -> subprocess.CompletedProcess[str]:
        return self.fakes.run(
            "standby-entrypoint.sh",
            ATODE_MIRROR_MAIN_HOST="100.64.0.1",
            ATODE_REPLICA_PASSWORD=PASSWORD,
            ATODE_POSTGRES_ENTRYPOINT=str(self.fakes.bin / "postgres-entrypoint"),
            **env,
        )

    def test_GH86_AC8_an_empty_volume_copies_the_main_database_once(self) -> None:
        result = self.start()
        self.assertEqual(result.returncode, 0, result.stderr)
        calls = self.fakes.calls()
        self.assertIn(
            "pg_basebackup --host 100.64.0.1 --port 5432 --username atode_replica "
            f"--pgdata {self.fakes.pgdata} --slot atode_mirror --write-recovery-conf "
            "--wal-method stream --checkpoint fast --no-password",
            calls,
        )
        self.assertIn("[password set: yes]", calls)
        self.assertIn("entrypoint postgres", calls)
        self.assertTrue((self.fakes.pgdata / "standby.signal").exists())

        self.fakes.log.write_text("", encoding="utf-8")
        result = self.start()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertNotIn("pg_basebackup", self.fakes.calls())
        self.assertIn("entrypoint postgres", self.fakes.calls())

    def test_GH86_AC8_the_password_stays_out_of_the_output(self) -> None:
        result = self.start(FAKE_BASEBACKUP_FAILS="1")
        self.assertNotEqual(result.returncode, 0)
        for text in (self.fakes.calls(), result.stdout, result.stderr):
            self.assertNotIn(PASSWORD, text)
        self.assertNotIn("entrypoint postgres", self.fakes.calls())

    def test_GH86_AC8_needs_the_main_host_and_the_password(self) -> None:
        for missing in ("ATODE_MIRROR_MAIN_HOST", "ATODE_REPLICA_PASSWORD"):
            env = {
                "ATODE_MIRROR_MAIN_HOST": "100.64.0.1",
                "ATODE_REPLICA_PASSWORD": PASSWORD,
                "ATODE_POSTGRES_ENTRYPOINT": str(self.fakes.bin / "postgres-entrypoint"),
            }
            del env[missing]
            result = self.fakes.run("standby-entrypoint.sh", **env)
            self.assertNotEqual(result.returncode, 0, missing)
            self.assertIn(missing, result.stderr)


class PromoteTest(unittest.TestCase):
    def setUp(self) -> None:
        self.fakes = Fakes()
        self.addCleanup(self.fakes.close)

    def promote(self, **env: str) -> subprocess.CompletedProcess[str]:
        return self.fakes.run(
            "promote.sh",
            ATODE_MIRROR_MAIN_HOST="100.64.0.1",
            ATODE_PROMOTE_CHECK_SECONDS="0",
            **env,
        )

    def test_GH86_AC10_refuses_while_the_main_postgres_answers(self) -> None:
        result = self.promote(FAKE_MAIN_READY="0")
        self.assertEqual(result.returncode, 3, result.stderr)
        self.assertIn("docker compose stop", result.stderr)
        self.assertNotIn("pg_promote", self.fakes.calls())

    def test_GH86_AC10_a_main_that_answers_on_the_last_check_also_refuses(self) -> None:
        # pg_isready 1 means "rejecting connections": the server is there.
        result = self.promote(FAKE_MAIN_READY="1")
        self.assertEqual(result.returncode, 3)
        self.assertNotIn("pg_promote", self.fakes.calls())

    def test_GH86_AC11_checks_three_times_then_promotes(self) -> None:
        result = self.promote(FAKE_REPLAYED_AFTER="2")
        self.assertEqual(result.returncode, 0, result.stderr)
        calls = self.fakes.calls()
        self.assertEqual(calls.count("pg_isready --host 100.64.0.1 --port 5432"), 3)
        self.assertGreaterEqual(int((self.fakes.tmp / "replay-checks").read_text()), 3)
        self.assertIn("pg_promote(true, 60)", calls)
        self.assertLess(calls.index("pg_last_wal_replay_lsn"), calls.index("pg_promote"))
        self.assertIn("2026-12-15 10:00:00+00", result.stdout)
        self.assertIn("/mirror/status", result.stdout)
        self.assertIn("DNS", result.stdout)

    def test_GH86_AC11_stops_when_the_changes_are_not_replayed(self) -> None:
        result = self.promote(FAKE_REPLAYED_AFTER="1000", ATODE_PROMOTE_REPLAY_SECONDS="1")
        self.assertEqual(result.returncode, 4, result.stderr)
        self.assertNotIn("pg_promote", self.fakes.calls())

    def test_GH86_AC11_a_promoted_database_needs_nothing(self) -> None:
        result = self.promote(FAKE_IN_RECOVERY="f")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("already", result.stdout)
        self.assertNotIn("pg_promote", self.fakes.calls())


class MirrorComposeTest(unittest.TestCase):
    """GH86-AC9 with the real `docker compose config`."""

    VALUES = {
        "ATODE_IMAGE": "ghcr.io/nakamadevs/atode-server@sha256:" + "b" * 64,
        "ATODE_MIRROR_MAIN_HOST": "100.64.0.1",
        "ATODE_REPLICA_PASSWORD": PASSWORD,
        "ATODE_DB_PASSWORD": "synthetic-db-password",
        "ATODE_API_TOKEN": "synthetic-api-token",
        "ATODE_OWNER_GITHUB_ID": "1",
        "ATODE_OWNER_GITHUB_LOGIN": "owner",
        "ATODE_ALLOWED_GITHUB_IDS": "1",
    }

    def setUp(self) -> None:
        if shutil.which("docker") is None:
            self.skipTest("docker is not installed")

    def config(self, values: dict[str, str]) -> subprocess.CompletedProcess[str]:
        env = {k: v for k, v in os.environ.items() if not k.startswith("ATODE_")}
        return subprocess.run(
            ["docker", "compose", "--project-directory", str(MIRROR), "-f", str(MIRROR / "compose.yaml"),
             "config", "--format", "json"],
            env={**env, **values}, capture_output=True, text=True, check=False, timeout=60,
        )

    def test_GH86_AC9_every_value_comes_from_the_environment(self) -> None:
        result = self.config(self.VALUES)
        self.assertEqual(result.returncode, 0, result.stderr)
        import json
        config = json.loads(result.stdout)
        server = config["services"]["server"]
        self.assertEqual(server["environment"]["ATODE_MIRROR"], "true")
        self.assertEqual(server["image"], self.VALUES["ATODE_IMAGE"])
        postgres = config["services"]["postgres"]
        self.assertEqual(postgres["environment"]["ATODE_MIRROR_MAIN_HOST"], "100.64.0.1")
        self.assertNotIn("ports", postgres)

    def test_GH86_AC9_a_missing_value_names_itself(self) -> None:
        for name in self.VALUES:
            values = dict(self.VALUES)
            del values[name]
            result = self.config(values)
            self.assertNotEqual(result.returncode, 0, name)
            self.assertIn(name, result.stderr)

    def test_GH86_AC9_the_example_lists_the_names_with_no_values(self) -> None:
        lines = [
            line for line in (MIRROR / "mirror.env.example").read_text(encoding="utf-8").splitlines()
            if line and not line.startswith("#")
        ]
        self.assertEqual(sorted(line.split("=", 1)[0] for line in lines), sorted(self.VALUES))
        for line in lines:
            self.assertTrue(line.endswith("="), line)


class ReplicationInstallTest(unittest.TestCase):
    """GH86-AC7: install-exe.sh adds the port file only when the owner asks."""

    def setUp(self) -> None:
        self.box = Box()
        self.addCleanup(self.box.close)
        incoming = self.box.upload()
        shutil.copy(ROOT / "deploy" / "compose.replication.yaml", incoming / "compose.replication.yaml")
        self.shared = self.box.root / "shared"
        self.shared.mkdir(parents=True, exist_ok=True)

    def dotenv(self) -> str:
        return (self.box.root / "releases" / RELEASE / ".env").read_text(encoding="utf-8")

    def test_GH86_AC7_no_replication_file_publishes_no_port(self) -> None:
        result = self.box.install()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertNotIn("COMPOSE_FILE", self.dotenv())

    def test_GH86_AC7_the_replication_file_adds_the_port_file(self) -> None:
        (self.shared / "replication.env").write_text("ATODE_REPLICATION_BIND=100.64.0.1\n", encoding="utf-8")
        result = self.box.install()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("COMPOSE_FILE=compose.yaml:compose.replication.yaml\n", self.dotenv())
        self.assertIn("ATODE_REPLICATION_BIND=100.64.0.1\n", self.dotenv())

    def test_GH86_AC7_a_bad_address_stops_the_install(self) -> None:
        for value in ("0.0.0.0", "100.64.0.1:5432", "mirror", "1.2.3.4 -p 1"):
            (self.shared / "replication.env").write_text(f"ATODE_REPLICATION_BIND={value}\n", encoding="utf-8")
            result = self.box.install()
            self.assertNotEqual(result.returncode, 0, value)
            self.assertIn("ATODE_REPLICATION_BIND", result.stderr)

    def test_GH86_AC7_the_port_file_binds_only_the_address(self) -> None:
        text = (ROOT / "deploy" / "compose.replication.yaml").read_text(encoding="utf-8")
        self.assertIn('"${ATODE_REPLICATION_BIND:?', text)
        self.assertIn('}:5432:5432"', text)
        self.assertNotIn("0.0.0.0", text.split("services:", 1)[1])


if __name__ == "__main__":
    unittest.main()
