"""Tests for scripts/proxy-post-probe.sh (GH38-AC1). Run with
`mise run scripts:test`.

The script runs with fake `curl` and `ssh`. The fake ssh records the SQL it
gets and keeps the token hash of the test account. The fake curl answers
like the exe.dev proxy in front of the Atode server: 401 unless the bearer
token has that hash, 200 for the first FAKE_PASS saves, and then `429` with
the body `Too Many Requests`.
"""

from __future__ import annotations

import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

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
    open(os.path.join(state, "links"), "w").write("")
elif "DELETE FROM account" in sql:
    for name in ("hash", "links"):
        try:
            os.remove(os.path.join(state, name))
        except FileNotFoundError:
            pass
    print(os.environ.get("FAKE_LEFT", "0"))
"""

FAKE_CURL = r"""#!/usr/bin/env python3
import hashlib, json, os, sys
args = sys.argv[1:]
out = data = headers_out = None
token = ""
sent_headers = []
i = 0
while i < len(args):
    a = args[i]
    if a == "--output":
        out = args[i + 1]; i += 1
    elif a == "--data":
        data = args[i + 1]; i += 1
    elif a == "--dump-header":
        headers_out = args[i + 1]; i += 1
    elif a in ("--write-out", "--max-time"):
        i += 1
    elif a == "--header":
        h = args[i + 1]; i += 1
        if h.startswith("@"):
            h = open(h[1:]).read()
        sent_headers.append(h.strip())
        if "Bearer " in h:
            token = h.split("Bearer ", 1)[1].strip()
    i += 1
state = os.environ["FAKE_STATE"]
def read(name):
    try:
        return open(os.path.join(state, name)).read()
    except FileNotFoundError:
        return None
with open(os.path.join(state, "requests"), "a") as log:
    log.write(json.dumps({"headers": sent_headers, "data": data}) + "\n")
def reply(code, body, headers=()):
    open(out, "w").write(body)
    if headers_out:
        lines = ["HTTP/2 %d" % code] + list(headers)
        open(headers_out, "w").write("\r\n".join(lines) + "\r\n\r\n")
    sys.stdout.write(str(code))
    sys.exit(0)
if read("hash") != hashlib.sha256(token.encode()).hexdigest():
    reply(401, "{}")
count_file = os.path.join(state, "count")
count = int(read("count") or 0) + 1
open(count_file, "w").write(str(count))
if count == int(os.environ.get("FAKE_ERROR_AT", "0")):
    reply(500, "Internal Server Error")
if count > int(os.environ.get("FAKE_PASS", "20")):
    headers = ["content-type: text/plain"]
    if os.environ.get("FAKE_CORS") == "1":
        headers.append("access-control-allow-origin: *")
    body = os.environ.get("FAKE_429_BODY", "Too Many Requests")
    reply(429, body, headers)
request = json.loads(data)
with open(os.path.join(state, "links"), "a") as f:
    for link in request["links"]:
        f.write(link["url"] + "\n")
reply(200, "[]", ["content-type: application/json",
                  "access-control-allow-origin: *"])
"""


class ProxyPostProbeTest(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.bin = self.tmp / "bin"
        self.bin.mkdir()
        for name, body in (("curl", FAKE_CURL), ("ssh", FAKE_SSH)):
            (self.bin / name).write_text(body, encoding="utf-8")
            (self.bin / name).chmod(0o755)
        self.evidence = self.tmp / "evidence"
        self.evidence.mkdir()
        self.log = self.tmp / "calls.log"
        self.log.touch()
        self.state = self.tmp / "state"
        self.state.mkdir()

    def probe(self, **env: str) -> subprocess.CompletedProcess[str]:
        python_dir = os.path.dirname(sys.executable)
        return subprocess.run(
            ["sh", str(ROOT / "scripts" / "proxy-post-probe.sh")],
            cwd=ROOT,
            env={
                "PATH": f"{self.bin}:{python_dir}:/usr/bin:/bin",
                "HOME": str(self.tmp),
                "ATODE_EVIDENCE_DIR": str(self.evidence),
                "ATODE_PUBLIC_URL": "https://atode.example",
                "ATODE_DEPLOY_HOST": "vm.example",
                "FAKE_LOG": str(self.log),
                "FAKE_STATE": str(self.state),
                **env,
            },
            capture_output=True,
            text=True,
            timeout=120,
            check=False,
        )

    def output(self) -> str:
        return (self.evidence / "proxy-post-probe-output.txt").read_text()

    def requests(self) -> list[str]:
        path = self.state / "requests"
        return path.read_text().splitlines() if path.exists() else []

    def test_gh38_ac1_prints_the_counts_the_first_429_and_the_rate(self) -> None:
        result = self.probe()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        out = self.output()
        self.assertEqual(out, result.stdout)
        self.assertEqual(len(self.requests()), 50)
        self.assertIn("Status counts: 200: 20, 429: 30, other: 0", out)
        self.assertRegex(out, r"First 429: call 21, \d+ s after the start")
        self.assertRegex(
            out,
            r"Passing rate after the first 429: 0 of 30 calls in \d+ s",
        )
        self.assertIn("First 429 body: Too Many Requests (the exe.dev proxy)", out)

    def test_gh38_ac1_deletes_every_link_it_saved(self) -> None:
        result = self.probe()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertFalse((self.state / "links").exists())
        self.assertFalse((self.state / "hash").exists())
        log = self.log.read_text()
        self.assertIn('DELETE FROM link WHERE "accountId"', log)
        self.assertIn("DELETE FROM account WHERE id", log)
        self.assertIn("INFO the test account, its client, its token, and its links are deleted", self.output())

    def test_gh38_ac1_uses_a_test_account_not_the_owners(self) -> None:
        self.probe()
        log = self.log.read_text()
        self.assertIn("'atode-proxy-probe'", log)
        self.assertRegex(log, r"INSERT INTO api_token .*\n\s+VALUES \('[0-9a-f]{64}'")
        for line in self.requests():
            self.assertIn("https://atode-probe.example/", line)

    def test_gh38_ac1_records_whether_the_429_allows_the_origin(self) -> None:
        self.probe()
        self.assertIn(
            "First 429 headers: Retry-After none, Access-Control-Allow-Origin none",
            self.output(),
        )
        for line in self.requests():
            self.assertIn("Origin: chrome-extension://", line)

        shutil.rmtree(self.state)
        self.state.mkdir()
        self.probe(FAKE_CORS="1")
        self.assertIn(
            "First 429 headers: Retry-After none, Access-Control-Allow-Origin *",
            self.output(),
        )

    def test_gh38_ac1_tells_the_m9_guard_from_the_proxy(self) -> None:
        self.probe(FAKE_429_BODY="Too many requests. Try again later.")
        self.assertIn("First 429 body: the M9 guard of the Atode server", self.output())

    def test_gh38_ac1_with_no_429_says_so(self) -> None:
        result = self.probe(FAKE_PASS="1000")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        out = self.output()
        self.assertIn("Status counts: 200: 50, 429: 0, other: 0", out)
        self.assertIn("First 429: none in 50 calls", out)

    def test_gh38_ac1_an_other_status_fails_and_still_cleans_up(self) -> None:
        result = self.probe(FAKE_ERROR_AT="5")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("other: 1", self.output())
        self.assertIn("FAIL", self.output())
        self.assertFalse((self.state / "hash").exists())

    def test_gh38_ac1_a_failed_seed_sends_no_call(self) -> None:
        result = self.probe(FAKE_SSH_FAIL="seed")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(self.requests(), [])

    def test_gh38_ac1_a_failed_cleanup_fails_the_probe(self) -> None:
        result = self.probe(FAKE_SSH_FAIL="cleanup")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("WARN could not delete the test account", self.output())

    def test_gh38_ac1_the_token_never_reaches_output_or_evidence(self) -> None:
        result = self.probe()
        token_hash = (self.log.read_text())
        tokens = set()
        for line in self.requests():
            tokens.update(re.findall(r"Bearer (atode_[A-Za-z0-9_-]+)", line))
        self.assertEqual(len(tokens), 1)
        token = tokens.pop()
        self.assertNotIn(token, result.stdout + result.stderr)
        self.assertNotIn(token, token_hash)
        for path in self.evidence.rglob("*"):
            if path.is_file():
                self.assertNotIn(token, path.read_text(errors="replace"))
        self.assertIn("PASS no evidence file holds the token", self.output())


if __name__ == "__main__":
    unittest.main()
