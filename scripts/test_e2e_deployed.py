"""Tests for scripts/e2e-deployed.sh (M7-AC10, M7-AC11, GH-61). Run with
`mise run scripts:test`.

The script runs with a fake `ssh` that records the SQL it gets and keeps the
token hash of the test account, and a fake E2E script (ATODE_E2E_SCRIPT)
that records what it got.
"""

from __future__ import annotations

import re
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TOKEN = "e" * 64
ACCOUNT = "00000000-0000-4000-8000-000000006101"

FAKE_SSH = r"""#!/usr/bin/env python3
import os, re, sys
sql = sys.stdin.read()
state = os.environ["FAKE_STATE"]
with open(os.environ["FAKE_LOG"], "a") as log:
    log.write("ssh " + " ".join(sys.argv[1:]) + "\n" + sql + "\n--\n")
seed = "INSERT INTO account" in sql
if os.environ.get("FAKE_SSH_FAIL") == ("seed" if seed else "cleanup"):
    sys.exit(1)
if seed:
    hash_ = re.search(r"VALUES \('([0-9a-f]{64})'", sql).group(1)
    open(os.path.join(state, "hash"), "w").write(hash_)
    session = re.search(r"INSERT INTO web_session[^;]*VALUES \('([0-9a-f]{64})'", sql)
    if session:
        open(os.path.join(state, "session-hash"), "w").write(session.group(1))
elif "DELETE FROM account" in sql:
    try:
        os.remove(os.path.join(state, "hash"))
    except FileNotFoundError:
        pass
    # The count of rows that are left, as psql prints it.
    print(os.environ.get("FAKE_LEFT", "0"))
"""

FAKE_E2E = """#!/bin/sh
hash=$(printf '%s' "$ATODE_E2E_TOKEN" | shasum -a 256 | cut -d' ' -f1)
{
  echo "args: $*"
  echo "url: $ATODE_E2E_SERVER_URL"
  echo "host: $ATODE_E2E_SSH_HOST"
  [ "$hash" = "$(cat "$FAKE_STATE/hash" 2>/dev/null)" ] && echo "token: right" || echo "token: wrong"
  session=$(printf '%s' "$ATODE_E2E_WEB_SESSION" | shasum -a 256 | cut -d' ' -f1)
  [ -n "$ATODE_E2E_WEB_SESSION" ] && [ "$session" = "$(cat "$FAKE_STATE/session-hash" 2>/dev/null)" ] \
    && echo "session: right" || echo "session: wrong"
  echo "output: $ATODE_E2E_OUTPUT"
} >>"$FAKE_LOG"
printf '%s' "$ATODE_E2E_TOKEN" >"$FAKE_STATE/token"
printf '%s' "$ATODE_E2E_WEB_SESSION" >"$FAKE_STATE/session"
echo "E2E ran" >"$ATODE_E2E_OUTPUT"
[ -n "${FAKE_LEAK:-}" ] && echo "leak $ATODE_E2E_TOKEN" >>"$ATODE_E2E_OUTPUT"
[ -n "${FAKE_LEAK_SESSION:-}" ] && echo "leak $ATODE_E2E_WEB_SESSION" >>"$ATODE_E2E_OUTPUT"
[ -n "${FAKE_E2E_KILL:-}" ] && kill -TERM "$PPID" && sleep 5
exit "${FAKE_E2E_STATUS:-0}"
"""


FAKE_FIND_CHECK = """#!/bin/sh
case $1 in
  seed-sql)
    echo "find-check seed-sql $2 $3" >>"$FAKE_LOG"
    echo "INSERT INTO link (url, \\"accountId\\") VALUES ('https://find-check.example/1', '$2');"
    ;;
  check)
    hash=$(printf '%s' "$ATODE_TOKEN" | shasum -a 256 | cut -d' ' -f1)
    {
      echo "find-check check $2"
      [ "$hash" = "$(cat "$FAKE_STATE/hash" 2>/dev/null)" ] && echo "find token: right" || echo "find token: wrong"
      [ -d "$ATODE_HOME" ] && [ -z "$(ls -A "$ATODE_HOME")" ] && echo "find home: new and empty"
    } >>"$FAKE_LOG"
    printf '%s' "$ATODE_HOME" >"$FAKE_STATE/find-home"
    echo "PASS text, each seeded link: 4 links in 9 ms"
    [ -n "${FAKE_FIND_LEAK:-}" ] && echo "leak $ATODE_TOKEN"
    exit "${FAKE_FIND_STATUS:-0}"
    ;;
esac
"""


class RedactTest(unittest.TestCase):
    """scripts/redact.sh hides the token that e2e.sh output could hold, for
    example in a failed expect() that prints the stored settings."""

    def redact(self, text: str, token: str) -> str:
        result = subprocess.run(
            ["sh", str(ROOT / "scripts" / "redact.sh")], input=text,
            env={"PATH": "/usr/bin:/bin", "ATODE_REDACT": token},
            capture_output=True, text=True, check=True, timeout=30,
        )
        return result.stdout

    def test_M7_AC10_replaces_every_copy_of_the_token(self) -> None:
        text = f"Expected: null\n  Actual: {{serverUrl: x, token: {TOKEN}}} {TOKEN}\nok\n"
        out = self.redact(text, TOKEN)
        self.assertNotIn(TOKEN, out)
        self.assertEqual(out.count("<redacted>"), 2)
        self.assertTrue(out.endswith("ok\n"))

    def test_M7_AC10_passes_text_through_without_a_token(self) -> None:
        self.assertEqual(self.redact("a.b*c\n", ""), "a.b*c\n")


class E2EScriptTest(unittest.TestCase):
    def test_M7_AC10_e2e_sh_redacts_before_it_writes_or_prints(self) -> None:
        script = (ROOT / "scripts" / "e2e.sh").read_text(encoding="utf-8")
        self.assertIn("ATODE_REDACT=${ATODE_E2E_TOKEN:-} sh scripts/redact.sh", script)

    def test_GH69_AC16_e2e_sh_redacts_the_web_session_too(self) -> None:
        script = (ROOT / "scripts" / "e2e.sh").read_text(encoding="utf-8")
        self.assertIn("ATODE_REDACT=${ATODE_E2E_WEB_SESSION:-} sh scripts/redact.sh", script)


class E2EDeployedTest(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.tmp, True)
        (self.tmp / "bin").mkdir()
        (self.tmp / "state").mkdir()
        for name, body in (("ssh", FAKE_SSH), ("fake-e2e.sh", FAKE_E2E),
                           ("fake-find-check", FAKE_FIND_CHECK)):
            (self.tmp / "bin" / name).write_text(body, encoding="utf-8")
            (self.tmp / "bin" / name).chmod(0o755)
        self.evidence = self.tmp / "evidence"
        self.log = self.tmp / "calls.log"
        self.log.touch()

    def run_script(self, **env: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            ["sh", str(ROOT / "scripts" / "e2e-deployed.sh")],
            cwd=ROOT,
            env={
                "PATH": f"{self.tmp / 'bin'}:/usr/bin:/bin",
                "HOME": str(self.tmp),
                "TMPDIR": str(self.tmp),
                "ATODE_EVIDENCE_DIR": str(self.evidence),
                "ATODE_E2E_SCRIPT": str(self.tmp / "bin" / "fake-e2e.sh"),
                "ATODE_FIND_CHECK": str(self.tmp / "bin" / "fake-find-check"),
                "FAKE_STATE": str(self.tmp / "state"),
                "FAKE_LOG": str(self.log),
                **env,
            },
            stdin=subprocess.DEVNULL,
            capture_output=True, text=True, check=False, timeout=60,
        )

    def token(self) -> str:
        """The token that the E2E run got."""
        return (self.tmp / "state" / "token").read_text()

    def test_M7_AC11_runs_the_e2e_against_the_deployed_server(self) -> None:
        result = self.run_script()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        calls = self.log.read_text()
        self.assertIn("url: https://atode.nakamadevs.com/", calls)
        self.assertIn("host: atode-hdd.exe.xyz", calls)
        self.assertIn("token: right", calls)
        self.assertIn(f"output: {self.evidence}/e2e-deployed-output.txt", calls)

    def test_M7_AC11_fails_when_the_e2e_fails(self) -> None:
        result = self.run_script(FAKE_E2E_STATUS="1")
        self.assertNotEqual(result.returncode, 0)

    def test_GH61_AC1_makes_the_test_account_before_the_run(self) -> None:
        result = self.run_script()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        calls = self.log.read_text()
        seed = calls.split("\n--\n")[0]
        self.assertIn("BEGIN;", seed)
        self.assertIn("COMMIT;", seed)
        self.assertIn(f"DELETE FROM link WHERE \"accountId\" = '{ACCOUNT}';", seed)
        self.assertIn(f"DELETE FROM account WHERE id = '{ACCOUNT}';", seed)
        self.assertIn(f"VALUES ('{ACCOUNT}', 'atode-e2e-deployed', now())", seed)
        # The extension trades a token for a device session, and the trade
        # deletes the token. A token with the seed hash of its client stays.
        hash_ = re.search(r"INSERT INTO api_token[^;]*VALUES \('([0-9a-f]{64})'", seed).group(1)
        self.assertRegex(seed, r"INSERT INTO client \(id, \"accountId\", label, \"createdAt\", \"seedHash\"\)")
        self.assertIn(f"'GH-61 deployed E2E', now(), '{hash_}')", seed)
        self.assertIn("INSERT INTO api_token", seed)
        self.assertLess(calls.index("INSERT INTO account"), calls.index("args:"))
        self.assertRegex(self.token(), r"^atode_[A-Za-z0-9_-]{43}$")

    def test_GH61_AC1_each_run_has_a_new_token(self) -> None:
        self.run_script()
        first = self.token()
        self.run_script()
        self.assertNotEqual(first, self.token())

    def test_GH61_AC2_never_reads_the_token_of_the_owner(self) -> None:
        self.run_script()
        self.assertNotIn("api-token", self.log.read_text())
        script = (ROOT / "scripts" / "e2e-deployed.sh").read_text(encoding="utf-8")
        self.assertNotIn("shared/api-token", script)

    def test_GH61_AC2_every_write_names_the_test_account(self) -> None:
        self.run_script()
        for line in self.log.read_text().splitlines():
            if re.match(r"\s*(DELETE|UPDATE)\b", line):
                self.assertIn(ACCOUNT, line)

    def test_GH61_AC3_removes_the_test_account_after_the_run(self) -> None:
        for env in ({}, {"FAKE_E2E_STATUS": "1"}, {"FAKE_E2E_KILL": "1"}):
            with self.subTest(env=env):
                self.log.write_text("")
                result = self.run_script(**env)
                calls = self.log.read_text()
                cleanup = calls[calls.index("args:"):]
                self.assertIn(f"DELETE FROM link WHERE \"accountId\" = '{ACCOUNT}';", cleanup)
                self.assertIn(f"DELETE FROM account WHERE id = '{ACCOUNT}';", cleanup)
                self.assertFalse((self.tmp / "state" / "hash").exists())
                self.assertEqual(result.returncode == 0, not env)
                self.assertIn("INFO the test account", result.stdout)

    def test_GH61_AC3_fails_when_rows_of_the_test_account_are_left(self) -> None:
        for env in ({"FAKE_LEFT": "2"}, {"FAKE_SSH_FAIL": "cleanup"}):
            with self.subTest(env=env):
                result = self.run_script(**env)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn(f"WARN could not delete the test account; delete account {ACCOUNT}", result.stdout)

    def test_GH61_AC1_stops_when_the_test_account_is_not_made(self) -> None:
        result = self.run_script(FAKE_SSH_FAIL="seed")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("FAIL could not make the test account", result.stdout)
        self.assertNotIn("args:", self.log.read_text())

    def test_M7_AC10_passes_the_token_only_in_the_environment(self) -> None:
        result = self.run_script()
        token = self.token()
        self.assertNotIn(token, result.stdout + result.stderr)
        self.assertNotIn(token, self.log.read_text())
        output = (self.evidence / "e2e-deployed-output.txt").read_text()
        self.assertIn("PASS no evidence file holds the token", output)
        # The script leaves no file with the token behind.
        left = [p for p in self.tmp.rglob("*") if p.is_file() and p.parent.name != "state"
                and token in p.read_text(errors="ignore")]
        self.assertEqual(left, [])

    def test_M7_AC10_fails_when_the_output_holds_the_token(self) -> None:
        result = self.run_script(FAKE_LEAK="1")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("FAIL an evidence file holds the token: e2e-deployed-output.txt", result.stdout)
        self.assertNotIn(self.token(), result.stdout + result.stderr)


    # GH69-AC16: a web session of the test account, for the web app.

    def session(self) -> str:
        """The web session value that the E2E run got."""
        return (self.tmp / "state" / "session").read_text()

    def test_GH69_AC16_makes_a_web_session_of_the_test_account(self) -> None:
        result = self.run_script()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        calls = self.log.read_text()
        seed = calls.split("\n--\n")[0]
        self.assertRegex(
            seed,
            r"INSERT INTO web_session \(\"sessionHash\", \"accountId\", \"createdAt\"\)\s*"
            rf"VALUES \('[0-9a-f]{{64}}', '{ACCOUNT}', now\(\)\);",
        )
        self.assertLess(seed.index("INSERT INTO api_token"), seed.index("INSERT INTO web_session"))
        self.assertIn("session: right", calls)
        self.assertRegex(self.session(), r"^[A-Za-z0-9_-]{43}$")
        self.assertNotEqual(self.session(), self.token())

    def test_GH69_AC16_each_run_has_a_new_web_session(self) -> None:
        self.run_script()
        first = self.session()
        self.run_script()
        self.assertNotEqual(first, self.session())

    def test_GH69_AC16_the_web_session_is_never_printed_or_left(self) -> None:
        result = self.run_script()
        session = self.session()
        self.assertNotIn(session, result.stdout + result.stderr)
        self.assertNotIn(session, self.log.read_text())
        output = (self.evidence / "e2e-deployed-output.txt").read_text()
        self.assertIn("PASS no evidence file holds the web session", output)
        left = [p for p in self.tmp.rglob("*") if p.is_file() and p.parent.name != "state"
                and session in p.read_text(errors="ignore")]
        self.assertEqual(left, [])

    def test_GH69_AC16_fails_when_the_output_holds_the_web_session(self) -> None:
        result = self.run_script(FAKE_LEAK_SESSION="1")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("FAIL an evidence file holds the web session: e2e-deployed-output.txt", result.stdout)
        self.assertNotIn(self.session(), result.stdout + result.stderr)

    def test_GH69_AC16_the_cleanup_counts_the_web_sessions_too(self) -> None:
        self.run_script()
        calls = self.log.read_text()
        cleanup = calls[calls.index("args:"):]
        self.assertIn(f"(SELECT count(*) FROM web_session WHERE \"accountId\" = '{ACCOUNT}')", cleanup)

    def test_GH97_AC22_seeds_the_find_check_links_in_the_test_account(self) -> None:
        result = self.run_script()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        calls = self.log.read_text()
        self.assertIn(f"find-check seed-sql {ACCOUNT} 00000000-0000-4000-8000-000000006102", calls)
        seed = calls.index("https://find-check.example/1")
        self.assertIn(ACCOUNT, calls[seed:calls.index("--", seed)])
        self.assertLess(calls.index("INSERT INTO account"), seed)
        self.assertLess(seed, calls.rindex("DELETE FROM account"))

    def test_GH97_AC23_runs_the_find_check_with_the_test_token(self) -> None:
        result = self.run_script()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        calls = self.log.read_text()
        self.assertIn("find-check check https://atode.nakamadevs.com/", calls)
        self.assertIn("find token: right", calls)
        self.assertIn("find home: new and empty", calls)
        self.assertFalse(Path((self.tmp / "state" / "find-home").read_text()).exists())
        output = (self.evidence / "e2e-deployed-output.txt").read_text()
        self.assertIn("PASS text, each seeded link: 4 links in 9 ms", output)
        self.assertIn("PASS link.find check", output)

    def test_GH97_AC24_a_failed_find_check_fails_the_run(self) -> None:
        result = self.run_script(FAKE_FIND_STATUS="1")
        self.assertEqual(result.returncode, 1)
        output = (self.evidence / "e2e-deployed-output.txt").read_text()
        self.assertIn("FAIL link.find check", output)
        self.assertIn("the test account, its client, its token, its web session, and its links are deleted", output)
        self.assertFalse((self.tmp / "state" / "hash").exists())

    def test_GH97_AC23_fails_when_the_find_check_output_holds_the_token(self) -> None:
        result = self.run_script(FAKE_FIND_LEAK="1")
        self.assertEqual(result.returncode, 1)
        output = (self.evidence / "e2e-deployed-output.txt").read_text()
        self.assertIn("FAIL the link.find check output holds the token", output)
        self.assertIn("PASS no evidence file holds the token", output)


if __name__ == "__main__":
    unittest.main()
