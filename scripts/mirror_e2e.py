"""The GH-86 mirror E2E: GH86-AC1, AC3, AC10, AC11, AC13, and AC15.

Run it with `mise run e2e:mirror`. It needs Docker and a server image from
this checkout (`mise run server:image`, or ATODE_IMAGE). It runs on the Mac
only, with synthetic data, and never touches a deployed server.

1. A main server (e2e/mirror/main.yaml) and the mirror of
   deploy/mirror/compose.yaml start on one Docker network, which stands for
   the tailnet. main-setup.sh prepares the main Postgres for the mirror
   address, and standby-entrypoint.sh copies the main database.
2. A synthetic account and token save 200 links in 2 calls, then 20 links
   one at a time. The run measures each delay until the mirror database has
   the link.
3. A save to the mirror gets 503. promote.sh refuses while the main
   Postgres answers.
4. The main server stops. promote.sh promotes the mirror, the mirror server
   starts as the main server by itself, and the token lists all 220 links
   from the mirror.

The output goes to build/evidence/gh86-mirror-e2e-output.txt. It never
holds a token or a password.
"""

from __future__ import annotations

import hashlib
import json
import os
import secrets
import statistics
import subprocess
import sys
import time
import urllib.error
import urllib.request
import uuid
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MIRROR_DIR = ROOT / "deploy" / "mirror"
E2E_DIR = ROOT / "e2e" / "mirror"
EVIDENCE = ROOT / "build" / "evidence" / "gh86-mirror-e2e-output.txt"
NETWORK = "atode-gh86-tailnet"
SUBNET = "172.29.86.0/24"
MAIN_ADDRESS = "172.29.86.10"
MIRROR_ADDRESS = "172.29.86.20"
MAIN_PORT = "18086"
MIRROR_PORT = "18087"
BASE = "https://gh86-mirror-e2e.example"
BULK = 200
SINGLE = 20
MAX_DELAY_SECONDS = 5.0
BUILD = "gh86-e2e/1.0.0"


class Run:
    def __init__(self) -> None:
        self.lines: list[str] = []
        self.secrets: list[str] = []
        self.db_password = secrets.token_hex(24)
        self.replica_password = secrets.token_hex(24)
        self.api_token = secrets.token_hex(32)
        self.token = "atode_" + secrets.token_urlsafe(32)[:43]
        self.secrets = [self.db_password, self.replica_password, self.api_token, self.token]
        image = os.environ.get("ATODE_IMAGE") or (ROOT / "build/server/image-tag").read_text().strip()
        self.env = {
            **{k: v for k, v in os.environ.items() if not k.startswith("ATODE_")},
            "ATODE_IMAGE": image,
            "ATODE_DB_PASSWORD": self.db_password,
            "ATODE_API_TOKEN": self.api_token,
            "ATODE_MAIN_PORT": MAIN_PORT,
            "ATODE_MIRROR_MAIN_HOST": MAIN_ADDRESS,
            "ATODE_REPLICA_PASSWORD": self.replica_password,
            "ATODE_OWNER_GITHUB_ID": "1",
            "ATODE_OWNER_GITHUB_LOGIN": "gh86-e2e-owner",
            "ATODE_ALLOWED_GITHUB_IDS": "1",
            "ATODE_MIRROR_PORT": MIRROR_PORT,
        }
        self.image = image

    # Output -------------------------------------------------------------

    def say(self, line: str) -> None:
        for value in self.secrets:
            line = line.replace(value, "[redacted]")
        print(line, flush=True)
        self.lines.append(line)

    def write_evidence(self) -> None:
        EVIDENCE.parent.mkdir(parents=True, exist_ok=True)
        EVIDENCE.write_text("\n".join(self.lines) + "\n", encoding="utf-8")

    # Docker -------------------------------------------------------------

    def run(self, *args: str, stdin: str | None = None, check: bool = True,
            env: dict[str, str] | None = None) -> subprocess.CompletedProcess[str]:
        result = subprocess.run(
            list(args), input=stdin, env=env or self.env, cwd=ROOT,
            capture_output=True, text=True, check=False, timeout=900,
        )
        if check and result.returncode != 0:
            self.say(f"FAIL {' '.join(args[:6])}: exit {result.returncode}")
            self.say((result.stdout + result.stderr)[-2000:])
            raise SystemExit(1)
        return result

    def main(self, *args: str, **kw) -> subprocess.CompletedProcess[str]:
        return self.run("docker", "compose", "-f", str(E2E_DIR / "main.yaml"), *args, **kw)

    def mirror(self, *args: str, **kw) -> subprocess.CompletedProcess[str]:
        return self.run(
            "docker", "compose", "--project-directory", str(MIRROR_DIR),
            "-f", str(MIRROR_DIR / "compose.yaml"), "-f", str(E2E_DIR / "mirror-network.yaml"),
            "-p", "atode-gh86-mirror", *args, **kw,
        )

    def sql(self, compose, query: str) -> str:
        result = compose(
            "exec", "-T", "postgres", "psql", "--username", "atode", "--dbname", "atode",
            "--no-psqlrc", "--tuples-only", "--no-align", "--quiet", "--command", query,
        )
        return result.stdout.strip()

    def down(self) -> None:
        self.main("down", "--volumes", "--remove-orphans", check=False)
        self.mirror("down", "--volumes", "--remove-orphans", check=False)
        self.run("docker", "network", "rm", NETWORK, check=False)

    # HTTP ---------------------------------------------------------------

    def call(self, port: str, body: dict, path: str = "/link") -> tuple[int, dict | None]:
        request = urllib.request.Request(
            f"http://127.0.0.1:{port}{path}",
            data=json.dumps(body).encode(),
            headers={"Content-Type": "application/json", "Authorization": f"Bearer {self.token}"},
            method="POST",
        )
        try:
            with urllib.request.urlopen(request, timeout=30) as response:
                return response.status, json.loads(response.read() or b"null")
        except urllib.error.HTTPError as error:
            text = error.read()
            try:
                return error.code, json.loads(text)
            except ValueError:
                return error.code, None
        except (urllib.error.URLError, ConnectionError, TimeoutError):
            return 0, None

    def status(self, port: str) -> dict | None:
        try:
            with urllib.request.urlopen(f"http://127.0.0.1:{port}/mirror/status", timeout=5) as response:
                return json.loads(response.read())
        except (urllib.error.URLError, ConnectionError, TimeoutError, ValueError):
            return None

    def wait(self, what: str, check, seconds: float) -> None:
        deadline = time.monotonic() + seconds
        while time.monotonic() < deadline:
            if check():
                return
            time.sleep(0.5)
        self.say(f"FAIL {what} within {seconds:.0f} seconds")
        raise SystemExit(1)

    # Links --------------------------------------------------------------

    @staticmethod
    def link(path: str) -> dict:
        url = f"{BASE}/{path}"
        now = time.strftime("%Y-%m-%dT%H:%M:%S.000Z", time.gmtime())
        return {"url": url, "normalizedUrl": url, "title": f"GH-86 synthetic {path}",
                "savedAt": now, "tags": [], "favorite": False, "source": "manual"}

    def save(self, port: str, links: list[dict]) -> int:
        code, _ = self.call(port, {"links": links, "method": "save"})
        return code

    def listed(self, port: str) -> set[str]:
        urls: set[str] = set()
        cursor = None
        for _ in range(50):
            code, body = self.call(port, {"build": BUILD, "cursor": cursor, "limit": 500, "method": "list"})
            if code != 200 or body is None:
                self.say(f"FAIL list on port {port}: HTTP {code}")
                raise SystemExit(1)
            urls.update(link["url"] for link in body["links"] if link["url"].startswith(BASE))
            if not body["hasMore"]:
                return urls
            cursor = body["cursor"]
        return urls

    def on_mirror(self, url: str) -> bool:
        return self.sql(self.mirror, f"SELECT count(*) FROM link WHERE url = '{url}'") == "1"


def main() -> int:
    run = Run()
    run.say("Atode GH-86 mirror E2E")
    run.say(f"date:   {time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime())}")
    commit = subprocess.run(["git", "rev-parse", "HEAD"], cwd=ROOT, capture_output=True, text=True).stdout.strip()
    run.say(f"commit: {commit}")
    run.say(f"image:  {run.image}")
    run.say("")
    run.down()
    try:
        return scenario(run)
    finally:
        if os.environ.get("ATODE_E2E_KEEP") != "1":
            run.down()
        run.write_evidence()


def scenario(run: Run) -> int:
    run.run("docker", "network", "create", "--subnet", SUBNET, NETWORK)

    # 1. The main server, a synthetic account and token, and main-setup.sh.
    run.main("up", "--detach", "--wait")
    account, client = str(uuid.uuid4()), str(uuid.uuid4())
    token_hash = hashlib.sha256(run.token.encode()).hexdigest()
    run.sql(run.main, (
        f"INSERT INTO account (id, \"githubLogin\", \"createdAt\") VALUES ('{account}', 'gh86-e2e', now());"
        f"INSERT INTO client (id, \"accountId\", label, \"createdAt\", \"seedHash\") "
        f"VALUES ('{client}', '{account}', 'GH-86 mirror E2E', now(), '{token_hash}');"
        f"INSERT INTO api_token (\"tokenHash\", \"clientId\", \"createdAt\") VALUES ('{token_hash}', '{client}', now());"
    ))
    run.wait("the main server answers", lambda: run.call(MAIN_PORT, {"build": BUILD, "cursor": None, "limit": 1, "method": "list"})[0] == 200, 120)
    run.say("PASS the main server answers with the synthetic token")
    setup = run.main(
        "exec", "-T", "-e", "ATODE_REPLICA_PASSWORD", "postgres", "sh", "-s", "--", MIRROR_ADDRESS,
        stdin=(MIRROR_DIR / "main-setup.sh").read_text(),
        env={**run.env, "ATODE_REPLICA_PASSWORD": run.replica_password},
    )
    run.say(f"PASS main-setup.sh: {setup.stdout.strip()}")
    again = run.main(
        "exec", "-T", "-e", "ATODE_REPLICA_PASSWORD", "postgres", "sh", "-s", "--", MIRROR_ADDRESS,
        stdin=(MIRROR_DIR / "main-setup.sh").read_text(),
        env={**run.env, "ATODE_REPLICA_PASSWORD": run.replica_password},
    )
    lines = run.main("exec", "-T", "postgres", "sh", "-c", "grep -c '^host replication atode_replica ' \"$PGDATA/pg_hba.conf\"").stdout.strip()
    slots = run.sql(run.main, "SELECT count(*) FROM pg_replication_slots WHERE slot_name = 'atode_mirror'")
    if again.returncode != 0 or lines != "1" or slots != "1":
        run.say(f"FAIL a second main-setup.sh run: {lines} pg_hba lines, {slots} slots")
        return 1
    run.say("PASS a second main-setup.sh run adds nothing: 1 pg_hba line, 1 slot")

    # 2. The mirror: the standby copies the main database.
    run.mirror("up", "--detach")
    run.wait(
        "the mirror database streams",
        lambda: run.sql(run.mirror, "SELECT status FROM pg_stat_wal_receiver") == "streaming" if run.mirror("ps", "--status", "running", "--quiet", "postgres", check=False).stdout.strip() else False,
        300,
    )
    run.say("PASS standby-entrypoint.sh copied the main database; the WAL receiver streams")
    run.wait("the mirror gate answers", lambda: (run.status(MIRROR_PORT) or {}).get("role") == "mirror", 120)
    state = run.status(MIRROR_PORT) or {}
    run.say(f"PASS GH86-AC2 /mirror/status: role={state.get('role')} receiver={state.get('receiver')}")

    # 3. Saves and the measured delay (GH86-AC13).
    # A save takes at most 100 links (LinkEndpoint.maxSaveBatch).
    for start in range(0, BULK, 100):
        code = run.save(MAIN_PORT, [run.link(f"bulk/{i}") for i in range(start, min(start + 100, BULK))])
        if code != 200:
            run.say(f"FAIL the save of links {start} to {start + 99}: HTTP {code}")
            return 1
    run.wait("the mirror has the 200 links", lambda: run.sql(run.mirror, f"SELECT count(*) FROM link WHERE url LIKE '{BASE}/bulk/%'") == str(BULK), 60)
    run.say(f"PASS the mirror has the {BULK} links of 2 saves of 100")
    delays = []
    for i in range(SINGLE):
        link = run.link(f"single/{i}")
        if run.save(MAIN_PORT, [link]) != 200:
            run.say(f"FAIL save {i}")
            return 1
        start = time.monotonic()
        while not run.on_mirror(link["url"]):
            if time.monotonic() - start > 30:
                run.say(f"FAIL link {i} did not reach the mirror in 30 seconds")
                return 1
        delays.append(time.monotonic() - start)
    worst = max(delays)
    run.say(
        f"delay from the save answer to the row on the mirror, {SINGLE} saves: "
        f"median {statistics.median(delays):.3f} s, max {worst:.3f} s "
        f"(each check is one docker exec psql, so the delay is an upper bound)"
    )
    if worst >= MAX_DELAY_SECONDS:
        run.say(f"FAIL GH86-AC13 a delay is not under {MAX_DELAY_SECONDS} seconds")
        return 1
    run.say(f"PASS GH86-AC13 each delay is under {MAX_DELAY_SECONDS:.0f} seconds")

    code = run.save(MIRROR_PORT, [run.link("refused")])
    if code != 503:
        run.say(f"FAIL GH86-AC1 a save to the mirror got {code}, not 503")
        return 1
    run.say("PASS GH86-AC1 a save to the mirror gets 503")

    promote_env = {**run.env, "ATODE_PROMOTE_CHECK_SECONDS": "1"}
    early = run.mirror(
        "exec", "-T", "-e", "ATODE_PROMOTE_CHECK_SECONDS", "postgres", "sh", "-s",
        stdin=(MIRROR_DIR / "promote.sh").read_text(), check=False, env=promote_env,
    )
    if early.returncode != 3:
        run.say(f"FAIL GH86-AC10 promote.sh with the main Postgres up exited {early.returncode}, not 3")
        return 1
    run.say("PASS GH86-AC10 promote.sh refuses while the main Postgres answers (exit 3)")

    # 4. The main server stops; promote; the client syncs against the mirror.
    run.main("stop", "server", "postgres")
    run.say("main server and main Postgres stopped")
    started = time.monotonic()
    promote = run.mirror(
        "exec", "-T", "-e", "ATODE_PROMOTE_CHECK_SECONDS", "postgres", "sh", "-s",
        stdin=(MIRROR_DIR / "promote.sh").read_text(), check=False, env=promote_env,
    )
    for line in promote.stdout.strip().splitlines():
        run.say(f"  promote.sh: {line}")
    if promote.returncode != 0:
        run.say(f"FAIL GH86-AC11 promote.sh exited {promote.returncode}: {promote.stderr.strip()}")
        return 1
    run.say("PASS GH86-AC11 promote.sh promoted the mirror database")
    promoted = time.monotonic()
    run.wait("the mirror server takes over", lambda: (run.status(MIRROR_PORT) or {}).get("role") == "main", 60)
    run.say(f"PASS GH86-AC3 the mirror server answers as the main server {time.monotonic() - promoted:.1f} s after the promotion")

    urls = run.listed(MIRROR_PORT)
    expected = {f"{BASE}/bulk/{i}" for i in range(BULK)} | {f"{BASE}/single/{i}" for i in range(SINGLE)}
    if urls != expected:
        run.say(f"FAIL GH86-AC15 the mirror lists {len(urls)} links, not {len(expected)}")
        return 1
    run.say(f"PASS GH86-AC15 the same token lists all {len(urls)} links from the promoted mirror")
    if run.save(MIRROR_PORT, [run.link("after-takeover")]) != 200:
        run.say("FAIL a save to the promoted mirror")
        return 1
    run.say(f"PASS the promoted mirror takes saves; takeover took {time.monotonic() - started:.1f} s from promote.sh")
    run.say("PASS no output line holds a token or a password (redacted before it is written)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
