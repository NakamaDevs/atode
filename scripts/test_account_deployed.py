"""Tests for scripts/account_deployed.py (GH-105, GH-106, GH-109, GH-110).
Run with `mise run scripts:test`.

The script runs against a small local HTTP server that answers like the
Atode server, and with a fake `ssh` that records the SQL. Each `broken`
value makes the fake wrong in one way: the check must then fail.
"""

from __future__ import annotations

import hashlib
import io
import json
import os
import re
import subprocess
import sys
import tempfile
import threading
import unittest
import zipfile
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ACCOUNT = "00000000-0000-4000-8000-000000006101"

FAKE_SSH = r"""#!/usr/bin/env python3
import os, re, sys
sql = sys.stdin.read()
state = os.environ["FAKE_STATE"]
with open(os.path.join(state, "sql.log"), "a") as log:
    log.write(" ".join(sys.argv[1:]) + "\n" + sql + "\n--\n")
def put(name, value):
    open(os.path.join(state, name), "w").write(value)
if "INSERT INTO account" in sql:
    if os.environ.get("FAKE_BROKEN") == "seed": sys.exit(1)
    put("account", "live")
    put("session", re.search(r"INSERT INTO web_session.*?'([0-9a-f]{64})'", sql, re.S).group(1))
    put("token", re.search(r"INSERT INTO api_token.*?'([0-9a-f]{64})'", sql, re.S).group(1))
    put("fresh", "yes")
elif "UPDATE web_session" in sql:
    put("fresh", "no" if "interval" in sql else "yes")
if "AS others" in sql:
    seen = os.path.join(state, "others")
    n = 1 if os.path.exists(seen) and os.environ.get("FAKE_BROKEN") == "others" else 2
    put("others", "x")
    print(n)
if "AS rows_left" in sql:
    broken = os.environ.get("FAKE_BROKEN")
    if "DELETE" in sql:
        print("3" if broken == "cleanup" else "0")
    else:
        live = open(os.path.join(state, "account")).read() == "live"
        print("3" if live or broken == "rows" else "0")
"""


class FakeAtode(BaseHTTPRequestHandler):
    broken = ""
    state: Path
    links: list[dict]
    articles: list[dict]

    def log_message(self, *_: object) -> None:
        pass

    def answer(self, code: int, body: object = None, headers: dict | None = None) -> None:
        data = body if isinstance(body, bytes) else json.dumps(body).encode()
        self.send_response(code)
        for name, value in (headers or {}).items():
            self.send_header(name, value)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def read_state(self, name: str) -> str:
        return (self.state / name).read_text()

    def session_ok(self) -> bool:
        found = re.search(r"atode_session=([^;]+)", self.headers.get("Cookie") or "")
        return (
            found is not None
            and self.read_state("account") == "live"
            and self.headers.get("Origin") == "https://atode.test"
            and hashlib.sha256(found.group(1).encode()).hexdigest() == self.read_state("session")
        )

    def token_ok(self) -> bool:
        token = (self.headers.get("Authorization") or "").removeprefix("Bearer ")
        return (
            self.read_state("account") == "live"
            and hashlib.sha256(token.encode()).hexdigest() == self.read_state("token")
        )

    def do_GET(self) -> None:  # noqa: N802
        if self.path == "/delete-account":
            self.answer(200, b"<html></html>")
        elif self.path.startswith("/oauth/authorize"):
            page = b"" if self.broken == "window" else b'<details id="sign-up">'
            self.answer(200, page, {"Set-Cookie": "atode_authz=flow; Path=/; HttpOnly"})
        else:
            self.answer(405, b"")

    def do_POST(self) -> None:  # noqa: N802
        raw = self.rfile.read(int(self.headers.get("Content-Length") or 0))
        if self.path == "/account/export":
            if not self.session_ok() and self.broken != "open-export":
                return self.answer(401, b"")
            return self.answer(200, self.zip())
        body = json.loads(raw)
        if self.path == "/auth/passkey/options":
            flow = "atode_authz=flow" in (self.headers.get("Cookie") or "")
            if self.broken == "invite":
                return self.answer(200, {})
            return self.answer(403 if flow else 400, {"error": "invite_invalid" if flow else "no_request"})
        method = body["method"]
        if self.path in ("/link", "/article"):
            if not self.token_ok():
                return self.answer(401, {})
            if method == "save":
                type(self).links = body["links"]
                return self.answer(200, [])
            if method == "put":
                type(self).articles = body["updates"]
                return self.answer(200, ["stored"])
            return self.answer(200, {"links": self.links})
        if not self.session_ok():
            return self.answer(401, {})
        tags = sorted({t for link in self.links for t in link["tags"] if t.startswith("session:")})
        fresh = self.read_state("fresh") == "yes"
        if method == "me":
            return self.answer(200, {"githubLogin": "atode-e2e-deployed", "freshSignIn": fresh})
        if method == "listSessions":
            return self.answer(200, [{"tag": t, "links": len(self.links)} for t in tags])
        if method in ("renameSession", "removeSession"):
            if body["tag"] not in tags:
                return self.answer(400, {"className": "InvalidUpdateRequest"})
            for link in self.links:
                link["tags"] = [] if method == "removeSession" else ["session:" + body["name"]]
            if method == "removeSession" and self.broken == "remove":
                type(self).links = []
            return self.answer(200, 3)
        if method == "startExport":
            return self.answer(200, {"state": "running", "links": 0})
        if method == "exportStatus":
            return self.answer(200, {"state": "ready", "links": 3, "bytes": len(self.zip())})
        if method == "deleteAccount":
            if not fresh and self.broken != "stale":
                return self.answer(400, {"className": "FreshSignInRequired"})
            if body["confirmation"] != "atode-e2e-deployed":
                return self.answer(400, {"className": "InvalidClientRequest"})
            (self.state / "account").write_text("gone")
            return self.answer(200, None)
        self.answer(404, {})

    def zip(self) -> bytes:
        out = io.BytesIO()
        with zipfile.ZipFile(out, "w") as archive:
            links = self.links[:1] if self.broken == "short-zip" else self.links
            secret = self.read_state("token") if self.broken == "secret-zip" else ""
            archive.writestr("b/account.json", json.dumps({"account": {"githubLogin": "atode-e2e-deployed"}, "x": secret}))
            archive.writestr("b/links.json", json.dumps(links))
            for n, article in enumerate(self.articles):
                archive.writestr(f"b/articles/{n}.md", article["markdown"])
            archive.writestr("b/manifest.json", "{}")
        return out.getvalue()


class AccountDeployedTest(unittest.TestCase):
    def check(self, broken: str = "") -> subprocess.CompletedProcess[str]:
        work = Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.state = work / "state"
        self.evidence = work / "evidence"
        bin_ = work / "bin"
        for folder in (self.state, bin_):
            folder.mkdir()
        (bin_ / "ssh").write_text(FAKE_SSH)
        (bin_ / "ssh").chmod(0o755)
        handler = type("Handler", (FakeAtode,), {"broken": broken, "state": self.state, "links": [], "articles": []})
        server = ThreadingHTTPServer(("127.0.0.1", 0), handler)
        self.addCleanup(server.server_close)
        self.addCleanup(server.shutdown)
        threading.Thread(target=server.serve_forever, daemon=True).start()
        return subprocess.run(
            [sys.executable, str(ROOT / "scripts" / "account_deployed.py")],
            env={
                **os.environ,
                "PATH": f"{bin_}:{os.environ['PATH']}",
                "ATODE_PUBLIC_URL": f"http://127.0.0.1:{server.server_port}",
                "ATODE_CHECK_ORIGIN": "https://atode.test",
                "ATODE_DEPLOY_HOST": "vm.test",
                "ATODE_EVIDENCE_DIR": str(self.evidence),
                "FAKE_STATE": str(self.state),
                "FAKE_BROKEN": broken,
            },
            capture_output=True,
            text=True,
            check=False,
            timeout=60,
        )

    def sql(self) -> str:
        return (self.state / "sql.log").read_text()

    def test_a_good_server_passes_and_the_evidence_has_the_output(self) -> None:
        result = self.check()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertNotIn("FAIL", result.stdout)
        for issue in ("#105", "#106", "#109", "#110"):
            self.assertIn(f"PASS {issue}", result.stdout)
        self.assertEqual((self.evidence / "account-deployed-output.txt").read_text(), result.stdout)

    def test_each_wrong_answer_fails_the_check_and_still_cleans_up(self) -> None:
        for broken in (
            "window", "invite", "open-export", "short-zip", "secret-zip",
            "remove", "stale", "rows", "others", "cleanup",
        ):
            with self.subTest(broken=broken):
                result = self.check(broken)
                self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
                self.assertRegex(result.stdout, r"(?m)^(FAIL|WARN) ")
                last = self.sql().rstrip("-\n ").split("\n--\n")[-1]
                self.assertIn(f"DELETE FROM account WHERE id = '{ACCOUNT}'", last)

    def test_a_failed_seed_stops_before_any_call(self) -> None:
        result = self.check("seed")
        self.assertEqual(result.returncode, 1)
        self.assertIn("FAIL could not make the test account", result.stdout)
        self.assertNotIn("PASS", result.stdout)

    def test_each_write_names_the_test_account_only(self) -> None:
        self.check()
        for statement in re.split(r";\s", self.sql()):
            if re.search(r"\b(DELETE|UPDATE|INSERT)\b", statement):
                self.assertIn("00000000-0000-4000-8000-00000000610", statement)

    def test_no_secret_is_in_the_output_the_arguments_or_the_sql(self) -> None:
        result = self.check()
        self.assertNotRegex(result.stdout + result.stderr + self.sql(), r"atode_[A-Za-z0-9_-]{43}")
        self.assertNotIn((self.state / "session").read_text(), result.stdout)


if __name__ == "__main__":
    unittest.main()
