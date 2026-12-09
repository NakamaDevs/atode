"""Tests for scripts/link-quota-deployed.sh (GH40-AC20). Run with
`mise run scripts:test`.

The script runs with fake `curl` and `ssh`. The fake ssh records the SQL it
gets and keeps the token hash and the limit of the test account. The fake
curl answers like the Atode server: 401 unless the bearer token has that
hash, and `save`, `update`, and `list` with the link limit of the account.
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
    limit = re.search(r"'atode-quota-check', now\(\), (\d+)\)", sql).group(1)
    open(os.path.join(state, "hash"), "w").write(hash_)
    open(os.path.join(state, "limit"), "w").write(limit)
    open(os.path.join(state, "links"), "w").write("")
elif "DELETE FROM account" in sql:
    for name in ("hash", "limit", "links"):
        try:
            os.remove(os.path.join(state, name))
        except FileNotFoundError:
            pass
    # The count of rows that are left, as psql prints it.
    print(os.environ.get("FAKE_LEFT", "0"))
"""

FAKE_CURL = r"""#!/usr/bin/env python3
import hashlib, json, os, sys
args = sys.argv[1:]
out = data = None
token = ""
i = 0
while i < len(args):
    a = args[i]
    if a == "--output":
        out = args[i + 1]; i += 1
    elif a == "--data":
        data = args[i + 1]; i += 1
    elif a in ("--write-out", "--max-time"):
        i += 1
    elif a == "--header":
        h = args[i + 1]; i += 1
        if h.startswith("@"):
            h = open(h[1:]).read()
        if "Bearer " in h:
            token = h.split("Bearer ", 1)[1].strip()
    i += 1
state = os.environ["FAKE_STATE"]
def read(name):
    try:
        return open(os.path.join(state, name)).read()
    except FileNotFoundError:
        return None
def reply(code, body):
    open(out, "w").write(json.dumps(body, separators=(",", ":")))
    sys.stdout.write(str(code))
    sys.exit(0)
open(os.path.join(state, "token-seen"), "w").write(token)
if read("hash") != hashlib.sha256(token.encode()).hexdigest():
    reply(401, {})
request = json.loads(data)
links = [u for u in read("links").split("\n") if u]
limit = int(read("limit"))
if os.environ.get("FAKE_ENFORCE") == "off":
    limit = 10**9
after = list(links)
if request["method"] == "save":
    for link in request["links"]:
        if link["url"] not in after:
            after.append(link["url"])
elif request["method"] == "update":
    for s in request["states"]:
        url = s["link"]["url"]
        if s["deletedAt"] is None and url not in after:
            after.append(url)
        if s["deletedAt"] is not None and url in after:
            after.remove(url)
elif request["method"] == "list":
    reply(200, {"links": [{"url": u} for u in links], "cursor": "1", "hasMore": False})
if os.environ.get("FAKE_UPDATE_REFUSES") == "1" and request["method"] == "update":
    after = links + ["x"] * 9
if len(after) > len(links) and len(after) > limit:
    reply(400, {"className": "LinkQuotaExceeded", "data": {
        "__className__": "LinkQuotaExceeded", "message": "full",
        "limit": limit, "liveLinks": len(links)}})
open(os.path.join(state, "links"), "w").write("\n".join(after))
reply(200, [])
"""


class LinkQuotaDeployedTest(unittest.TestCase):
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

    def check(self, **env: str) -> subprocess.CompletedProcess[str]:
        python_dir = os.path.dirname(sys.executable)
        return subprocess.run(
            ["sh", str(ROOT / "scripts" / "link-quota-deployed.sh")],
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
            capture_output=True, text=True, check=False, timeout=60,
        )

    def output(self) -> str:
        return (self.evidence / "link-quota-deployed-output.txt").read_text()

    def test_GH40_AC20_passes_against_a_server_with_the_limit(self) -> None:
        result = self.check()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        output = self.output()
        for line in (
            "INFO made the test account with a limit of 3 links",
            "PASS save of 3 links works (200)",
            "PASS list holds 3 links (3)",
            "PASS save of 1 more link is refused with LinkQuotaExceeded and the limit 3 (400)",
            "PASS the refused call stored nothing: list holds 3 links (3)",
            "PASS update with 1 delete and 1 new link works at the limit (200)",
            "PASS list still holds 3 links (3)",
            "PASS no evidence file holds the token",
            "INFO the test account, its client, its token, and its links are deleted",
            "Link limit check passed.",
        ):
            self.assertIn(line, output)
        self.assertEqual(result.stdout, output)

    def test_GH40_AC20_the_account_is_deleted_at_the_end(self) -> None:
        self.check()
        log = self.log.read_text()
        last = log.rstrip().removesuffix("--").rstrip().split("\n--\n")[-1]
        self.assertIn("DELETE FROM link WHERE \"accountId\" = '00000000-0000-4000-8000-000000004001'", last)
        self.assertIn("DELETE FROM account WHERE id = '00000000-0000-4000-8000-000000004001'", last)
        self.assertNotIn("INSERT", last)
        self.assertFalse((self.state / "hash").exists())

    def test_GH40_AC20_the_test_account_cannot_sign_in_and_has_its_own_limit(self) -> None:
        self.check()
        log = self.log.read_text()
        self.assertIn(
            "INSERT INTO account (id, \"githubLogin\", \"createdAt\", \"maxLinks\")\n"
            "  VALUES ('00000000-0000-4000-8000-000000004001', 'atode-quota-check', now(), 3);",
            log,
        )
        self.assertNotIn("githubUserId", log)
        self.assertNotIn("UPDATE", log)

    def test_GH40_AC20_only_the_hash_of_the_token_leaves_the_mac(self) -> None:
        result = self.check()
        token = (self.state / "token-seen").read_text()
        self.assertRegex(token, r"^atode_[A-Za-z0-9_-]{43}$")
        for text in (self.log.read_text(), result.stdout, result.stderr, self.output()):
            self.assertNotIn(token, text)
            self.assertIsNone(re.search(r"atode_[A-Za-z0-9_-]{43}", text))

    def test_GH40_AC20_fails_when_the_server_has_no_limit(self) -> None:
        result = self.check(FAKE_ENFORCE="off")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("FAIL save of 1 more link answered 200, not 400", result.stdout)
        self.assertIn("Link limit check failed.", result.stdout)
        self.assertIn("INFO the test account, its client, its token, and its links are deleted", result.stdout)
        self.assertFalse((self.state / "hash").exists())

    def test_GH40_AC20_fails_when_a_delete_does_not_make_room(self) -> None:
        result = self.check(FAKE_UPDATE_REFUSES="1")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("FAIL update with 1 delete and 1 new link works at the limit (400)", result.stdout)

    def test_GH40_AC20_stops_when_the_account_cannot_be_made(self) -> None:
        result = self.check(FAKE_SSH_FAIL="seed")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("FAIL could not make the test account on vm.example", result.stdout)
        self.assertNotIn("PASS", result.stdout)
        # It still removes what the failed insert could have left.
        self.assertIn("DELETE FROM account", self.log.read_text().split("\n--\n")[-2])

    def test_GH40_AC20_warns_and_fails_when_the_cleanup_fails(self) -> None:
        result = self.check(FAKE_SSH_FAIL="cleanup")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("WARN could not delete the test account", result.stdout)

    def test_GH40_AC20_warns_and_fails_when_rows_are_left(self) -> None:
        # psql exits 0 also when a row stays, so the script counts the rows.
        result = self.check(FAKE_LEFT="2")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("WARN could not delete the test account", result.stdout)
        self.assertNotIn("its links are deleted", result.stdout)

    def test_GH40_AC20_the_token_is_never_a_process_argument(self) -> None:
        script = (ROOT / "scripts" / "link-quota-deployed.sh").read_text()
        for line in script.splitlines():
            words = line.strip().split()
            if words and words[0] in ("grep", "curl", "ssh", "shasum"):
                self.assertNotIn("$token", line, line)


if __name__ == "__main__":
    unittest.main()
