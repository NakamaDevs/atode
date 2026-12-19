"""Check the account calls on the deployed Atode server: sessions (GH-109),
the full export (GH-106), the deletion (GH-105), and the sign-up section of
the sign-in window (GH-110). `mise run e2e:account:deployed` runs it.

It uses the synthetic account of `mise run e2e:deployed` only
(`atode-e2e-deployed`), so do not run the two at the same time. The script:

1. makes a token and a web session value here, and inserts the account, one
   client, and the two SHA-256 hashes with psql over ssh. The client has no
   seed hash, because the server refuses to delete an account that has one;
2. saves three links with one session tag, and one article, then lists,
   renames, and removes the session;
3. makes an export, downloads it, and reads the zip;
4. opens the sign-in window and sends an invite that does not exist. It
   makes no invite and no second account;
5. sees the deletion refused with a wrong name, with an old session, and
   with the token, then deletes the account. No row may stay, and the
   number of other accounts may not change;
6. deletes the account with SQL, also after a failure or a signal.

The token and the session value stay in the memory of this process. They go
to the server in headers, only their hashes go to the VM, and they are never
printed. The output goes to stdout and to
<evidence>/account-deployed-output.txt.

ATODE_PUBLIC_URL and ATODE_DEPLOY_HOST come from scripts/atode-hosts.sh.
ATODE_EVIDENCE_DIR (default build/evidence) and ATODE_CHECK_ORIGIN (default
the public URL) exist for the tests.

The script uses only the standard library.
"""

from __future__ import annotations

import hashlib
import io
import json
import os
import re
import secrets
import signal
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
import zipfile
from datetime import datetime, timezone
from pathlib import Path

# The same ids as scripts/e2e-deployed.sh.
ACCOUNT = "00000000-0000-4000-8000-000000006101"
CLIENT = "00000000-0000-4000-8000-000000006102"
NAME = "atode-e2e-deployed"
EXTENSION_REDIRECT = "https://hcmmleoimidfhekojfiemiehkocohfod.chromiumapp.org/oauth"
TEXT = "# Synthetic\n\nThe article of the account check.\n"
EXPORT_SECONDS = 60

ROWS_LEFT = f"""SELECT (SELECT count(*) FROM account WHERE id = '{ACCOUNT}')
  + (SELECT count(*) FROM link WHERE "accountId" = '{ACCOUNT}')
  + (SELECT count(*) FROM client WHERE "accountId" = '{ACCOUNT}')
  + (SELECT count(*) FROM api_token WHERE "clientId" = '{CLIENT}')
  + (SELECT count(*) FROM device_session WHERE "clientId" = '{CLIENT}')
  + (SELECT count(*) FROM web_session WHERE "accountId" = '{ACCOUNT}')
  + (SELECT count(*) FROM backup_report WHERE "accountId" = '{ACCOUNT}')
  AS rows_left;
"""
OTHERS = f"SELECT count(*) AS others FROM account WHERE id <> '{ACCOUNT}';\n"
REMOVE = f"""DELETE FROM link WHERE "accountId" = '{ACCOUNT}';
DELETE FROM account WHERE id = '{ACCOUNT}';
"""


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *_: object) -> None:
        return None


class Check:
    def __init__(self) -> None:
        self.url = os.environ["ATODE_PUBLIC_URL"].rstrip("/")
        self.origin = os.environ.get("ATODE_CHECK_ORIGIN") or self.url
        self.host = os.environ["ATODE_DEPLOY_HOST"]
        evidence = Path(os.environ.get("ATODE_EVIDENCE_DIR") or "build/evidence")
        evidence.mkdir(parents=True, exist_ok=True)
        self.out = evidence / "account-deployed-output.txt"
        self.out.write_text("", encoding="utf-8")
        self.token = "atode_" + secrets.token_urlsafe(32)
        self.session = secrets.token_urlsafe(32)
        self.open = urllib.request.build_opener(NoRedirect).open
        self.failed = False

    # Output ---------------------------------------------------------------

    def say(self, line: str) -> None:
        print(line, flush=True)
        with self.out.open("a", encoding="utf-8") as file:
            file.write(line + "\n")

    def check(self, ok: bool, text: str) -> None:
        self.say(f"{'PASS' if ok else 'FAIL'} {text}")
        self.failed = self.failed or not ok

    # Calls ----------------------------------------------------------------

    def sql(self, query: str) -> str | None:
        """The output of [query] on the production database, or None."""
        result = subprocess.run(
            [
                "ssh", self.host,
                "cd atode/current && docker compose exec -T postgres psql --username atode "
                "--dbname atode --quiet --tuples-only --no-align --set ON_ERROR_STOP=1",
            ],
            input=query, capture_output=True, text=True, check=False, timeout=120,
        )
        return result.stdout.strip() if result.returncode == 0 else None

    def send(
        self, path: str, data: bytes | None = None, **headers: str,
    ) -> tuple[int, bytes, dict[str, str]]:
        request = urllib.request.Request(
            self.url + path, data=data,
            headers={name.replace("_", "-"): value for name, value in headers.items()},
        )
        try:
            with self.open(request, timeout=60) as answer:
                return answer.status, answer.read(), dict(answer.headers)
        except urllib.error.HTTPError as error:
            return error.code, error.read(), dict(error.headers)
        except (urllib.error.URLError, TimeoutError) as error:
            return 0, type(error).__name__.encode(), {}

    def call(self, path: str, body: dict, **headers: str) -> tuple[int, object]:
        code, raw, _ = self.send(
            path, json.dumps(body).encode(), Content_Type="application/json", **headers,
        )
        try:
            return code, json.loads(raw) if raw else None
        except ValueError:
            return code, raw.decode("utf-8", "replace")

    def account(self, method: str, **arguments: object) -> tuple[int, object]:
        return self.call(
            "/account", {"method": method, **arguments},
            Cookie=f"atode_session={self.session}", Origin=self.origin,
        )

    def device(self, path: str, method: str, **arguments: object) -> tuple[int, object]:
        return self.call(
            path, {"method": method, **arguments}, Authorization=f"Bearer {self.token}",
        )

    # Steps ----------------------------------------------------------------

    def seed(self) -> bool:
        token, session = (hashlib.sha256(v.encode()).hexdigest() for v in (self.token, self.session))
        return self.sql(f"""BEGIN;
{REMOVE}INSERT INTO account (id, "githubLogin", "createdAt")
  VALUES ('{ACCOUNT}', '{NAME}', now());
INSERT INTO client (id, "accountId", label, "createdAt")
  VALUES ('{CLIENT}', '{ACCOUNT}', 'GH-105 account check', now());
INSERT INTO api_token ("tokenHash", "clientId", "createdAt")
  VALUES ('{token}', '{CLIENT}', now());
INSERT INTO web_session ("sessionHash", "accountId", "createdAt")
  VALUES ('{session}', '{ACCOUNT}', now());
COMMIT;
""") is not None

    def live_links(self) -> int:
        code, body = self.device("/link", "list", cursor=None, limit=100)
        return len(body["links"]) if code == 200 and isinstance(body, dict) else -1

    def sessions(self) -> dict[str, int]:
        _, body = self.account("listSessions", limit=10)
        return {row["tag"]: row["links"] for row in body} if isinstance(body, list) else {"error": 0}

    def check_sessions(self, stamp: str) -> None:
        at = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.000Z")
        urls = [f"https://account-check.example/{stamp}/{n}" for n in range(3)]
        code, _ = self.device("/link", "save", links=[
            {
                "url": url, "normalizedUrl": url, "title": f"Account check {n}", "savedAt": at,
                "tags": ["session:Account check"], "favorite": False, "source": "manual",
            }
            for n, url in enumerate(urls)
        ])
        self.check(code == 200 and self.live_links() == 3, f"three synthetic links are saved ({code})")
        code, body = self.device(
            "/article", "put", onlyIfMissing=False,
            updates=[{"normalizedUrl": urls[0], "markdown": TEXT, "source": "synthetic"}],
        )
        self.check(code == 200 and body == ["stored"], f"one synthetic article is saved ({code})")

        found = self.sessions()
        self.check(found == {"session:Account check": 3}, "#109 the session list has one session with 3 links")
        code, body = self.account("renameSession", tag="session:Account check", name="Renamed check")
        self.check(
            (code, body) == (200, 3) and self.sessions() == {"session:Renamed check": 3},
            f"#109 a rename changes the 3 links ({code})",
        )
        code, body = self.account("removeSession", tag="session:Renamed check")
        self.check(
            (code, body) == (200, 3) and self.sessions() == {} and self.live_links() == 3,
            f"#109 a removal takes the tag, and the 3 links stay ({code})",
        )

    def download(self, **headers: str) -> tuple[int, bytes]:
        code, raw, _ = self.send(
            "/account/export", b"", Content_Type="application/x-www-form-urlencoded", **headers,
        )
        return code, raw

    def check_export(self) -> None:
        clock = time.monotonic()
        code, body = self.account("startExport")
        state = body.get("state") if isinstance(body, dict) else None
        while code == 200 and state == "running" and time.monotonic() - clock < EXPORT_SECONDS:
            time.sleep(0.5)
            code, body = self.account("exportStatus")
            state = body.get("state") if isinstance(body, dict) else None
        self.check(state == "ready", f"#106 the export is {state} after {time.monotonic() - clock:.1f} s")

        cookie = f"atode_session={self.session}"
        codes = [
            self.download(Origin=self.origin)[0],
            self.download(Cookie=cookie, Origin="https://other.example")[0],
            self.download(Authorization=f"Bearer {self.token}", Origin=self.origin)[0],
        ]
        self.check(
            codes == [401, 401, 401],
            f"#106 no session, another origin, and a token get no file ({codes})",
        )
        code, raw = self.download(Cookie=cookie, Origin=self.origin)
        files: dict[str, bytes] = {}
        try:
            with zipfile.ZipFile(io.BytesIO(raw)) as archive:
                if archive.testzip() is None:
                    files = {name.split("/", 1)[-1]: archive.read(name) for name in archive.namelist()}
            links = len(json.loads(files["links.json"]))
            owner = json.loads(files["account.json"])["account"]["githubLogin"]
        except (zipfile.BadZipFile, KeyError, ValueError):
            links, owner = -1, None
        self.check(
            links == 3 and owner == NAME and "manifest.json" in files and TEXT.encode() in files.values(),
            f"#106 the zip has the account, {links} links, and the article ({code}, {len(raw)} bytes)",
        )
        hidden = [self.token, self.session]
        hidden += [hashlib.sha256(value.encode()).hexdigest() for value in hidden]
        self.check(
            bool(files) and not any(value.encode() in data for data in files.values() for value in hidden),
            "#106 the zip has no token, no session, and no hash of them",
        )

    def check_window(self) -> None:
        challenge = secrets.token_urlsafe(32)
        query = urllib.parse.urlencode({
            "response_type": "code", "client_id": "atode-chrome-extension",
            "redirect_uri": EXTENSION_REDIRECT, "state": secrets.token_urlsafe(16),
            "code_challenge": challenge, "code_challenge_method": "S256",
        })
        code, page, headers = self.send(f"/oauth/authorize?{query}")
        self.check(
            code == 200 and b'id="sign-up"' in page,
            f"#110 the sign-in window has the section for an invite ({code})",
        )
        flow = re.search(r"atode_authz=[^;]+", headers.get("Set-Cookie") or headers.get("set-cookie") or "")
        body = {"purpose": "register", "invite": "A" * 43, "displayName": "Nobody", "handoff": True}
        code, answer = self.call("/auth/passkey/options", body, Origin=self.origin)
        self.check(
            code == 400 and answer == {"error": "no_request"},
            f"#110 an invite with no open window is refused ({code})",
        )
        code, answer = self.call(
            "/auth/passkey/options", body, Origin=self.origin, Cookie=flow.group(0) if flow else "",
        )
        self.check(
            code == 403 and answer == {"error": "invite_invalid"},
            f"#110 an invite that does not exist is refused in the window ({code})",
        )

    def refused(self, confirmation: str, reason: str) -> bool:
        code, body = self.account("deleteAccount", confirmation=confirmation)
        return code == 400 and reason in json.dumps(body)

    def check_deletion(self, others: str | None) -> None:
        code, _, _ = self.send("/delete-account")
        self.check(code == 200, f"#105 the page /delete-account opens ({code})")
        self.check(
            self.refused("not the name", "InvalidClientRequest"), "#105 a wrong name deletes nothing",
        )
        where = f"WHERE \"accountId\" = '{ACCOUNT}'"
        self.sql(f"UPDATE web_session SET \"createdAt\" = now() - interval '11 minutes' {where};\n")
        self.check(
            self.refused(NAME, "FreshSignInRequired"), "#105 a session of 11 minutes needs a new sign-in",
        )
        self.sql(f'UPDATE web_session SET "createdAt" = now() {where};\n')
        code, _ = self.device("/account", "deleteAccount", confirmation=NAME)
        self.check(code == 401, f"#105 a device token cannot delete ({code})")
        self.check(self.live_links() == 3, "#105 the 3 links are there before the deletion")

        clock = time.monotonic()
        code, _ = self.account("deleteAccount", confirmation=NAME)
        self.check(code == 200, f"#105 the deletion works ({code}, {time.monotonic() - clock:.1f} s)")
        left = self.sql(ROWS_LEFT)
        self.check(left == "0", f"#105 the database has {left} rows of the account")
        codes = [
            self.account("me")[0],
            self.device("/link", "list", cursor=None, limit=1)[0],
            self.download(Cookie=f"atode_session={self.session}", Origin=self.origin)[0],
        ]
        self.check(
            codes == [401, 401, 401], f"#105 the session, the token, and the export are gone ({codes})",
        )
        now = self.sql(OTHERS)
        self.check(
            others is not None and now == others,
            f"#105 the number of other accounts is the same ({others}, then {now})",
        )

    def run(self) -> int:
        stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
        self.say(f"Atode account check of {self.url}, {stamp}")
        others = self.sql(OTHERS)
        try:
            if not self.seed():
                self.check(False, f"could not make the test account on {self.host}")
                return 1
            self.check_sessions(stamp)
            self.check_export()
            self.check_window()
            self.check_deletion(others)
        finally:
            if self.sql(REMOVE + ROWS_LEFT) == "0":
                self.say("INFO the test account and its data are deleted")
            else:
                self.say(f"WARN could not delete the test account; delete account {ACCOUNT} and its links by hand")
                self.failed = True
        self.say(f"Account check {'FAILED' if self.failed else 'passed'}.")
        return 1 if self.failed else 0


def stop(*_: object) -> None:
    raise SystemExit(1)


if __name__ == "__main__":
    for name in (signal.SIGHUP, signal.SIGINT, signal.SIGTERM):
        signal.signal(name, stop)
    sys.exit(Check().run())
