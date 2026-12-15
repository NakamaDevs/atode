"""Measure the Atode server with many links in one account (GH-77).

    python scripts/load_links.py                  # mise run load:links
    python scripts/load_links.py --links 20000    # a smaller run
    python scripts/load_links.py --keep           # keep the database
    python scripts/load_links.py --check          # fail when a number is over its limit

The script never touches a deployed server. It makes a new database in the
local `atode-postgres` container, starts the server of this checkout on a
free loopback port, and gives the account of that server synthetic links
with SQL. Each link has a `goodlinks` namespace in `customAttributes` of
about 1 KiB, as the GoodLinks import of #41 makes it.

It then measures:

- the size of the `link` table and of each index;
- the plan and the time of each SQL query of the link paths;
- the first full sync of a new client (`link.changes` with 500 states a
  page): pages, bytes, time, the 429 answers, and the memory of the server;
- one page of `link.list`, the change feed after one change, and `save`,
  `update`, and `putAttributes` calls of 100 links.

The output goes to stdout and to build/evidence/load-links-output.txt, and
the numbers go to build/evidence/load-links.json. No output holds the
token. The script uses only the standard library. It needs `dart` and
`docker` on PATH, and `mise run server:db:up` first.
"""

from __future__ import annotations

import argparse
import gzip
import hashlib
import json
import os
import re
import secrets
import signal
import socket
import subprocess
import sys
import threading
import time
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SERVER = ROOT / "packages" / "atode_server"
CONTAINER = "atode-postgres"
PAGE = 500
BATCH = 100
DATABASE = re.compile(r"^atode_load_[0-9]+_[0-9a-f]{8}$")

# The SQL of the link paths, as packages/atode_server sends it. A plan of a
# query with a sequential scan of `link`, or a sort of every row of the
# account, is a finding.
QUERIES = {
    "feed, first page (link.changes)": (
        'SELECT * FROM link WHERE "changeSeq" > 0 AND "accountId" = \'{account}\' '
        'ORDER BY "changeSeq" LIMIT 501'
    ),
    "feed, last page (link.changes)": (
        'SELECT * FROM link WHERE "changeSeq" > {late} AND "accountId" = \'{account}\' '
        'ORDER BY "changeSeq" LIMIT 501'
    ),
    "feed, live links only (link.list)": (
        'SELECT * FROM link WHERE "changeSeq" > {late} AND "accountId" = \'{account}\' '
        'AND "deletedAt" IS NULL ORDER BY "changeSeq" LIMIT 501'
    ),
    "newest 50 links (account.recentLinks)": (
        'SELECT id FROM link WHERE "accountId" = \'{account}\' AND "deletedAt" IS NULL '
        'ORDER BY "savedAt" DESC, "normalizedUrl" COLLATE "C" ASC LIMIT 50'
    ),
    "archived links, first page (account.archivedLinks)": (
        'SELECT id FROM link WHERE "accountId" = \'{account}\' AND "deletedAt" IS NULL '
        'AND "archivedAt" IS NOT NULL '
        'ORDER BY "savedAt" DESC, "normalizedUrl" COLLATE "C" ASC LIMIT 100'
    ),
    "archived links, offset 50000 (account.archivedLinks)": (
        'SELECT id FROM link WHERE "accountId" = \'{account}\' AND "deletedAt" IS NULL '
        'AND "archivedAt" IS NOT NULL '
        'ORDER BY "savedAt" DESC, "normalizedUrl" COLLATE "C" ASC LIMIT 100 OFFSET 50000'
    ),
    "one page of 5000 titles (search_links of /mcp)": (
        'SELECT id, title, url, "savedAt"::text AS saved, "normalizedUrl" FROM link '
        'WHERE "accountId" = \'{account}\' AND "deletedAt" IS NULL AND "archivedAt" IS NULL '
        "AND \"savedAt\" <= '2020-01-01'::timestamp AND (\"savedAt\" < '2020-01-01'::timestamp "
        "OR \"normalizedUrl\" COLLATE \"C\" > 'https://load.example/a/5') "
        'ORDER BY link."savedAt" DESC, "normalizedUrl" COLLATE "C" ASC LIMIT 5000'
    ),
    "20 unread links (list_links of /mcp)": (
        'SELECT id FROM link WHERE "accountId" = \'{account}\' AND "deletedAt" IS NULL '
        'AND "archivedAt" IS NULL AND "readAt" IS NULL '
        'ORDER BY "savedAt" DESC, "normalizedUrl" COLLATE "C" ASC LIMIT 20'
    ),
    "a link by its ref (get_link of /mcp)": (
        'SELECT id FROM link WHERE "accountId" = \'{account}\' AND "deletedAt" IS NULL '
        "AND left(encode(sha256(convert_to(\"normalizedUrl\", 'UTF8')), 'hex'), 8) = '0a1b2c3d'"
    ),
    "live link count (the link limit of a save)": (
        'SELECT count(*) FROM link WHERE "accountId" = \'{account}\' AND "deletedAt" IS NULL'
    ),
    "one link by its key (save, update, putAttributes)": (
        'SELECT * FROM link WHERE "accountId" = \'{account}\' '
        "AND \"normalizedUrl\" = 'https://load.example/a/75000'"
    ),
}


# The limits of `--check`. They are wide, so a slower computer passes, and
# a change that reads every link of the account again does not.
INDEXED = (
    "feed, first page (link.changes)",
    "feed, last page (link.changes)",
    "feed, live links only (link.list)",
    "newest 50 links (account.recentLinks)",
    "one page of 5000 titles (search_links of /mcp)",
    "20 unread links (list_links of /mcp)",
    "one link by its key (save, update, putAttributes)",
)
MAX_PAGE_P95_MS = 1000
MAX_CALL_MS = 2000
MAX_MCP_MS = 2000
MAX_MEMORY_MIB = 300
# The server compresses the sync pages (GH-79). Measured: about 6 %.
MAX_WIRE_PERCENT = 50


def problems(results: dict) -> list[str]:
    """What in the results of a run is over a limit of `--check`."""
    found = []
    for name in INDEXED:
        plan = results["queries"][name]["plan"]
        if any(step.startswith("Seq Scan") for step in plan):
            found.append(f"the query \"{name}\" reads the whole link table")
    sync = results["firstSync"]
    if sync["pageP95Ms"] > MAX_PAGE_P95_MS:
        found.append(f"a page of the first sync takes {sync['pageP95Ms']} ms (95th percentile), over {MAX_PAGE_P95_MS}")
    for name, millis in results["calls"].items():
        if millis > MAX_CALL_MS:
            found.append(f"{name} takes {millis} ms, over {MAX_CALL_MS}")
    for name, call in results["mcp"].items():
        if call["error"]:
            found.append(f"the MCP call \"{name}\" gave a tool error")
        if call["ms"] > MAX_MCP_MS:
            found.append(f"the MCP call \"{name}\" takes {call['ms']} ms, over {MAX_MCP_MS}")
    if sync["wireMegabytes"] > sync["megabytes"] * MAX_WIRE_PERCENT / 100:
        found.append(
            f"the first sync sends {sync['wireMegabytes']} MB on the wire, over {MAX_WIRE_PERCENT} % "
            f"of its {sync['megabytes']} MB of JSON: the server does not compress the sync pages"
        )
    for name in ("memoryPeakMiB",):
        if sync[name] > MAX_MEMORY_MIB:
            found.append(f"the server uses {sync[name]} MiB in the first sync, over {MAX_MEMORY_MIB}")
    if results["mcpMemoryPeakMiB"] > MAX_MEMORY_MIB:
        found.append(f"the server uses {results['mcpMemoryPeakMiB']} MiB in the MCP calls, over {MAX_MEMORY_MIB}")
    return found


def say(text: str, out) -> None:
    print(text, flush=True)
    out.write(text + "\n")
    out.flush()


def check_database_name(name: str) -> str:
    """Refuses a name that this script did not make."""
    if not DATABASE.match(name):
        raise ValueError(f"{name} is not a database of the load test")
    return name


def psql(database: str, sql: str) -> str:
    result = subprocess.run(
        [
            "docker", "exec", "-i", CONTAINER, "psql", "--username", "postgres",
            "--dbname", database, "--quiet", "--tuples-only", "--no-align",
            "--set", "ON_ERROR_STOP=1",
        ],
        input=sql, capture_output=True, text=True, check=False,
    )
    if result.returncode != 0:
        raise RuntimeError(f"psql failed: {result.stderr.strip()[:400]}")
    return result.stdout.strip()


def seed_sql(account: str, client: str, links: int) -> str:
    """The SQL that gives `account` that many synthetic links.

    Three of ten links are archived, seven of ten are read, and one of fifty
    is a tombstone. The words of a title repeat, so a search finds many.
    """
    if not re.fullmatch(r"[0-9a-f-]{36}", account) or not re.fullmatch(r"[0-9a-f-]{36}", client):
        raise ValueError("the account and the client must be UUIDs")
    if not 1 <= links <= 250_000:
        raise ValueError("the number of links must be from 1 to 250000")
    return f"""
INSERT INTO link (id, url, "normalizedUrl", title, "savedAt", tags, favorite,
  "readAt", "archivedAt", source, "readChangedAt", "archivedChangedAt",
  "tagsChangedAt", "favoriteChangedAt", "attributesChangedAt", "deletedAt",
  "changeSeq", "accountId", "clientId", "customAttributes")
SELECT n, 'https://load.example/a/' || g, 'https://load.example/a/' || g,
  'Load link ' || g || ' ' || (ARRAY['alpha','bravo','charlie','delta','echo','foxtrot','golf'])[1 + g % 7]
    || ' ' || md5(g::text),
  t, CASE WHEN g % 5 = 0 THEN '["load","tag' || (g % 40) || '"]' ELSE '[]' END::json,
  g % 25 = 0,
  CASE WHEN g % 10 < 7 THEN t + interval '1 day' END,
  CASE WHEN g % 10 < 3 THEN t + interval '2 days' END,
  'goodLinks', t, t, t, t, t,
  CASE WHEN g % 50 = 49 THEN t + interval '3 days' END,
  n, '{account}', '{client}',
  jsonb_build_object('goodlinks', jsonb_build_object(
    'source', 'goodlinks', 'importedAt', '2026-12-14T10:00:00.000Z',
    'fields', jsonb_build_object('id', md5(g::text), 'author', 'Author ' || (g % 900),
      'wordCount', 300 + g % 4000, 'summary', repeat(md5(g::text) || ' ', 24)),
    'highlights', CASE WHEN g % 20 = 0 THEN jsonb_build_array(jsonb_build_object(
      'id', md5('h' || g), 'content', repeat('highlight text ', 20))) ELSE '[]'::jsonb END))
    -- GH-97: a note on 1 link in 30, with a word of no title.
    || CASE WHEN g % 30 = 0 THEN jsonb_build_object('atode', jsonb_build_object(
      'note', 'A note about the kestrel ' || g)) ELSE '{{}}'::jsonb END
FROM (SELECT g, nextval('link_id_seq') AS n,
        timestamp '2015-01-01' + g * interval '40 minutes' AS t
      FROM generate_series(1, {links}) AS g) AS s;
-- GH-97: article text of about 2 KB on 1 link in 10. The word osprey is
-- in the article of 1 link in 100 only.
INSERT INTO article ("linkId", markdown, source, sha256, bytes, "updatedAt")
SELECT id, m, 'goodlinks', encode(sha256(convert_to(m, 'UTF8')), 'hex'),
  octet_length(m), "savedAt"
FROM (SELECT id, "savedAt", '# Article ' || g || E'\n\n'
        || repeat('A paragraph of article text ' || md5(g::text) || '. ', 40)
        || CASE WHEN g % 100 = 0 THEN ' The osprey dives.' ELSE '' END AS m
      FROM (SELECT id, "savedAt", substring(url FROM '[0-9]+$')::int AS g FROM link
            WHERE "accountId" = '{account}' AND "deletedAt" IS NULL) AS l
      WHERE g % 10 = 0) AS a;
ANALYZE link;
ANALYZE article;
"""


# GH-97: the queries of link.find that the measurement times. Each runs
# twice; the second time counts, so a cold cache does not decide.
FIND_QUERIES = {
    "text, a word of 1 in 7 titles": {"text": "charlie"},
    "text, a word of 1 note in 30": {"text": "kestrel"},
    "text, a word of 1 article in 100": {"text": "osprey"},
    "text, a word of one link": {"text": "@one"},
    "text, a word of no link": {"text": "zulu"},
    "text, two words": {"text": "charlie kestrel"},
    "unread, not archived": {"read": False, "archived": False},
    "archived": {"archived": True},
    "tag of 1 link in 40": {"tags": ["tag5"]},
    "with highlights": {"hasHighlights": True},
    "with article text": {"hasArticle": True},
    "source goodLinks (each link)": {"source": "goodLinks"},
    "source manual (no link)": {"source": "manual"},
    "saved in one month": {"savedFrom": "2020-03-01T00:00:00.000Z", "savedBefore": "2020-04-01T00:00:00.000Z"},
    "attribute, author of 1 link in 900": {"attributes": '{"goodlinks":{"fields":{"author":"Author 17"}}}'},
    "attribute, no link": {"attributes": '{"goodlinks":{"fields":{"author":"Nobody"}}}'},
    "attribute of each link": {"attributes": '{"goodlinks":{"source":"goodlinks"}}'},
    "text, tag, and attribute": {"text": "charlie", "tags": ["tag5"],
                                 "attributes": '{"goodlinks":{"fields":{"author":"Author 5"}}}'},
}

# The SQL of link.find for the plans, as PostgresLinkStore.findPage makes it.
FIND_WORD = (
    "id IN (SELECT id FROM link AS found WHERE found.\"accountId\" = '{account}' AND "
    "atode_link_search(title, url, tags, found.\"customAttributes\") @@ to_tsquery('simple', '{word}:*') "
    "UNION ALL SELECT \"linkId\" FROM article WHERE "
    "to_tsvector('simple'::regconfig, left(markdown, 100000)) @@ to_tsquery('simple', '{word}:*'))"
)
FIND_PLANS = {
    "text, a word of 1 in 7 titles": FIND_WORD.replace("{word}", "charlie"),
    "text, a word of 1 note in 30": FIND_WORD.replace("{word}", "kestrel"),
    "text, a word of 1 article in 100": FIND_WORD.replace("{word}", "osprey"),
    "attribute, author of 1 link in 900": "\"customAttributes\" @> '{{\"goodlinks\":{{\"fields\":{{\"author\":\"Author 17\"}}}}}}'::jsonb",
    "attribute, no link": "\"customAttributes\" @> '{{\"goodlinks\":{{\"fields\":{{\"author\":\"Nobody\"}}}}}}'::jsonb",
    "attribute of each link": "\"customAttributes\" @> '{{\"goodlinks\":{{\"source\":\"goodlinks\"}}}}'::jsonb",
}


def find_section(api: "Api", database: str, account: str, out) -> dict:
    """Times link.find for a text search and each filter, and gives the
    plans of three queries (GH97-AC20)."""
    one = psql(database, "SELECT md5('75000')").strip()[:12]
    found: dict[str, dict] = {}
    for name, query in FIND_QUERIES.items():
        if query.get("text") == "@one":
            query = {"text": one}
        body = {"method": "find", "query": query, "limit": 50}
        for _ in range(2):
            answer, size, seconds = api.call("link", body)
        found[name] = {"ms": round(seconds * 1000), "links": len(answer["states"]),
                       "more": answer.get("cursor") is not None, "bytes": size}
        say(f"{found[name]['ms']:7d} ms  {len(answer['states']):3d} links"
            f"{'+' if answer.get('cursor') else ' '} {name}", out)
    plans: dict[str, dict] = {}
    say("\nPlans of link.find (EXPLAIN ANALYZE):", out)
    for name, where in FIND_PLANS.items():
        # As PostgresLinkStore.findPage: an expression order with attributes.
        order = "(link.\"savedAt\" + interval '0 s')" if "customAttributes\" @>" in where else "link.\"savedAt\""
        sql = (
            f"SELECT id FROM link WHERE \"accountId\" = '{account}' AND \"deletedAt\" IS NULL "
            f"AND {where.format(account=account)} "
            f"ORDER BY {order} DESC, \"normalizedUrl\" COLLATE \"C\" ASC LIMIT 51"
        )
        plan = psql(database, f"EXPLAIN (ANALYZE, BUFFERS OFF, COSTS OFF, TIMING OFF, SUMMARY ON) {sql}")
        millis = float(re.search(r"Execution Time: ([0-9.]+) ms", plan).group(1))
        indexes = sorted(set(re.findall(r"(?:Index|Bitmap Index) (?:Only )?Scan(?: Backward)? (?:using|on) (\w+)", plan)))
        plans[name] = {"ms": millis, "indexes": indexes, "plan": plan}
        say(f"{millis:9.1f} ms  {name}: {', '.join(indexes) or 'no index'}", out)
        say(plan, out)
    return {"calls": found, "plans": plans}


def free_port() -> int:
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        return sock.getsockname()[1]


def tree_rss_kb(pid: int) -> int:
    """The resident memory of a process and its children, in KiB."""
    rows = subprocess.run(
        ["ps", "-axo", "pid=,ppid=,rss="], capture_output=True, text=True, check=False
    ).stdout.split("\n")
    parents: dict[int, list[int]] = {}
    rss: dict[int, int] = {}
    for row in rows:
        parts = row.split()
        if len(parts) == 3:
            child, parent, size = (int(part) for part in parts)
            parents.setdefault(parent, []).append(child)
            rss[child] = size
    total, todo = 0, [pid]
    while todo:
        current = todo.pop()
        total += rss.get(current, 0)
        todo.extend(parents.get(current, []))
    return total


class Memory:
    """Samples the memory of the server while a measurement runs."""

    def __init__(self, pid: int) -> None:
        self.pid = pid
        self.peak = 0
        self._stop = threading.Event()
        self._thread = threading.Thread(target=self._run, daemon=True)

    def _run(self) -> None:
        while not self._stop.is_set():
            self.peak = max(self.peak, tree_rss_kb(self.pid))
            self._stop.wait(0.25)

    def __enter__(self) -> "Memory":
        self.peak = tree_rss_kb(self.pid)
        self._thread.start()
        return self

    def __exit__(self, *_: object) -> None:
        self._stop.set()
        self._thread.join()


class Api:
    """Calls the server as a client does. It never prints the token."""

    def __init__(self, url: str, token: str) -> None:
        self.url = url
        self._token = token
        self.waits = 0
        self.waited = 0.0
        # The bytes on the wire of the last call, compressed or not (GH79-AC6).
        self.last_wire = 0

    def call(self, endpoint: str, body: dict) -> tuple[dict | list, int, float]:
        """Returns the answer, its size in bytes of JSON, and the time of the
        call that worked. It asks for gzip, as the clients do, and keeps the
        bytes on the wire in `last_wire`. A 429 answer waits as
        `Retry-After` says, then tries again."""
        data = json.dumps(body).encode()
        while True:
            request = urllib.request.Request(
                f"{self.url}/{endpoint}", data=data,
                headers={
                    "Authorization": f"Bearer {self._token}",
                    "Content-Type": "application/json",
                    "Accept-Encoding": "gzip",
                },
            )
            started = time.monotonic()
            try:
                with urllib.request.urlopen(request, timeout=120) as response:
                    wire = response.read()
                    packed = response.headers.get("Content-Encoding", "").strip().lower() == "gzip"
                raw = gzip.decompress(wire) if packed else wire
                self.last_wire = len(wire)
                return json.loads(raw), len(raw), time.monotonic() - started
            except urllib.error.HTTPError as error:
                if error.code != 429:
                    raise RuntimeError(f"{endpoint}.{body.get('method')} answered {error.code}") from None
                wait = float(error.headers.get("Retry-After") or 1)
                self.waits += 1
                self.waited += wait
                time.sleep(wait)


def mcp_session_sql(account: str, access_hash: str) -> str:
    """The SQL that gives `account` one MCP client with a device session,
    as a sign-in through /oauth makes it. Only the hash of the token goes
    to the database."""
    if not re.fullmatch(r"[0-9a-f-]{36}", account) or not re.fullmatch(r"[0-9a-f]{64}", access_hash):
        raise ValueError("the account must be a UUID and the hash 64 hexadecimal characters")
    return f"""
WITH made AS (
  INSERT INTO client ("accountId", label, "createdAt", kind, method)
  VALUES ('{account}', 'Load test MCP client', now() AT TIME ZONE 'utc', 'mcp', 'passkey')
  RETURNING id)
INSERT INTO device_session ("clientId", "refreshHash", "accessHash",
  "accessIssuedAt", "createdAt", "lastUsedAt")
SELECT id, md5(random()::text), '{access_hash}', now() AT TIME ZONE 'utc',
  now() AT TIME ZONE 'utc', now() AT TIME ZONE 'utc' FROM made;
"""


def mcp_call(url: str, token: str, tool: str, arguments: dict) -> tuple[str, int, float]:
    """Calls one tool of /mcp. Returns the answer text, its size in bytes,
    and the time."""
    body = json.dumps({
        "jsonrpc": "2.0", "id": 1, "method": "tools/call",
        "params": {
            "name": tool, "arguments": arguments,
            "_meta": {
                "io.modelcontextprotocol/protocolVersion": "2026-07-28",
                "io.modelcontextprotocol/clientInfo": {"name": "atode-load", "version": "0.0.0"},
                "io.modelcontextprotocol/clientCapabilities": {},
            },
        },
    }).encode()
    request = urllib.request.Request(
        f"{url}/mcp", data=body,
        headers={
            "Authorization": f"Bearer {token}", "Content-Type": "application/json",
            "Accept": "application/json, text/event-stream",
            "Mcp-Protocol-Version": "2026-07-28", "Mcp-Method": "tools/call", "Mcp-Name": tool,
        },
    )
    started = time.monotonic()
    try:
        with urllib.request.urlopen(request, timeout=300) as response:
            raw = response.read()
    except urllib.error.HTTPError as error:
        raise RuntimeError(f"the MCP tool {tool} answered {error.code}") from None
    return raw.decode("utf-8", "replace"), len(raw), time.monotonic() - started


def link_data(index: int, when: str) -> dict:
    url = f"https://load.example/new/{index}"
    return {
        "url": url, "normalizedUrl": url, "title": f"New load link {index}",
        "savedAt": when, "tags": [], "favorite": False, "source": "manual",
    }


def compact(value: object) -> int:
    """The bytes of a value as compact JSON."""
    return len(json.dumps(value, separators=(",", ":"), ensure_ascii=False).encode())


def page_parts(states: list[dict]) -> dict[str, int]:
    """The bytes of each part of the states of one `link.changes` page.

    `customAttributes` is JSON text in a JSON string on the wire. The parts
    of it are measured in that text, and `attributes: escapes` is what the
    string adds.
    """
    parts = {
        "base fields": 0, "clocks": 0, "attributes: fields": 0, "attributes: highlights": 0,
        "attributes: other": 0, "attributes: escapes": 0,
    }
    for state in states:
        link = dict(state["link"])
        raw = link.pop("customAttributes", None)
        parts["base fields"] += compact(link)
        parts["clocks"] += compact({key: value for key, value in state.items() if key != "link"})
        if raw is None:
            continue
        text = raw if isinstance(raw, str) else json.dumps(raw, separators=(",", ":"))
        parts["attributes: escapes"] += compact(raw) - len(text.encode()) if isinstance(raw, str) else 0
        fields = highlights = 0
        for namespace in json.loads(text).values():
            if isinstance(namespace, dict):
                fields += compact(namespace.get("fields", {}))
                highlights += compact(namespace.get("highlights", []))
        parts["attributes: fields"] += fields
        parts["attributes: highlights"] += highlights
        parts["attributes: other"] += len(text.encode()) - fields - highlights
    return parts


def percentile(values: list[float], share: float) -> float:
    ordered = sorted(values)
    return ordered[min(len(ordered) - 1, int(len(ordered) * share))]


def run(arguments: argparse.Namespace, out) -> dict:
    database = check_database_name(f"atode_load_{os.getpid()}_{secrets.token_hex(4)}")
    token = secrets.token_hex(32)
    port, admin_port = free_port(), free_port()
    results: dict = {"links": arguments.links}
    say(f"Atode load test with {arguments.links} links, {time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime())}", out)
    commit = subprocess.run(
        ["git", "rev-parse", "--short", "HEAD"], capture_output=True, text=True, cwd=ROOT, check=False
    ).stdout.strip()
    say(f"Commit {commit}. Server: a `dart build cli` bundle (AOT, as the image has it), "
        "development mode, on 127.0.0.1.", out)
    bundle = ROOT / "build" / "load" / "server"
    built = subprocess.run(
        ["dart", "build", "cli", "--output", str(bundle)], cwd=SERVER, capture_output=True, text=True, check=False
    )
    if built.returncode != 0:
        raise RuntimeError(f"dart build cli failed: {(built.stdout + built.stderr).strip()[-400:]}")
    subprocess.run(["docker", "exec", CONTAINER, "createdb", "--username", "postgres", database], check=True)
    server = None
    try:
        environment = {
            **os.environ,
            "SERVERPOD_API_SERVER_PORT": str(port),
            "SERVERPOD_API_SERVER_PUBLIC_PORT": str(port),
            "SERVERPOD_WEB_SERVER_PORT": str(admin_port),
            "SERVERPOD_WEB_SERVER_PUBLIC_PORT": str(admin_port),
            "SERVERPOD_PASSWORD_atodeApiToken": token,
            "ATODE_OWNER_GITHUB_ID": "1",
            "ATODE_OWNER_GITHUB_LOGIN": "atode-load-owner",
            "SERVERPOD_DATABASE_NAME": database,
        }
        for name in arguments.env:
            key, _, value = name.partition("=")
            environment[key] = value
        log = open(ROOT / "build" / "evidence" / "load-links-server.log", "w", encoding="utf-8")
        server = subprocess.Popen(
            [str(bundle / "bundle" / "bin" / "main"), "--mode", "development", "--apply-migrations"],
            cwd=SERVER, env=environment, stdout=log, stderr=subprocess.STDOUT, start_new_session=True,
        )
        api = Api(f"http://127.0.0.1:{port}", token)
        deadline = time.monotonic() + 180
        while True:
            try:
                api.call("link", {"method": "list", "cursor": None, "limit": 1})
                break
            except (urllib.error.URLError, ConnectionError, RuntimeError):
                if server.poll() is not None or time.monotonic() > deadline:
                    raise RuntimeError("the server did not start; see build/evidence/load-links-server.log") from None
                time.sleep(1)
        ids = psql(database, 'SELECT "accountId" || \' \' || id FROM client ORDER BY "createdAt" LIMIT 1')
        account, client = ids.split()
        results["memoryIdleMiB"] = round(tree_rss_kb(server.pid) / 1024)

        started = time.monotonic()
        psql(database, seed_sql(account, client, arguments.links))
        say(f"Seeded {arguments.links} links with SQL in {time.monotonic() - started:.1f} s.", out)

        say("\n## Database size", out)
        sizes = psql(database, """
SELECT 'rows ' || count(*) FROM link;
SELECT 'table with TOAST ' || pg_size_pretty(pg_table_size('link'));
SELECT 'index ' || indexrelname || ' ' || pg_size_pretty(pg_relation_size(indexrelid))
  FROM pg_stat_user_indexes WHERE relname = 'link' ORDER BY indexrelname;
SELECT 'total ' || pg_size_pretty(pg_total_relation_size('link'));
SELECT 'total bytes ' || pg_total_relation_size('link');
SELECT 'mean customAttributes bytes ' || round(avg(octet_length("customAttributes"::text))) FROM link;
SELECT 'article rows ' || count(*) || ', mean bytes ' || round(avg(bytes)) FROM article;
SELECT 'article table with TOAST ' || pg_size_pretty(pg_table_size('article'));
SELECT 'article index ' || indexrelname || ' ' || pg_size_pretty(pg_relation_size(indexrelid))
  FROM pg_stat_user_indexes WHERE relname = 'article' ORDER BY indexrelname;
""")
        say(sizes, out)
        results["totalBytes"] = int(re.search(r"total bytes (\d+)", sizes).group(1))

        say("\n## Query plans", out)
        late = int(psql(database, 'SELECT max("changeSeq") - 400 FROM link'))
        results["queries"] = {}
        for name, template in QUERIES.items():
            sql = template.format(account=account, late=late)
            plan = psql(database, f"EXPLAIN (ANALYZE, BUFFERS OFF, COSTS OFF, TIMING OFF, SUMMARY ON) {sql}")
            millis = float(re.search(r"Execution Time: ([0-9.]+) ms", plan).group(1))
            scans = sorted(set(re.findall(r"(Seq Scan on link|Incremental Sort|Sort Method: external merge|Index (?:Only )?Scan(?: Backward)? using \w+|Bitmap Heap Scan on link)", plan)))
            results["queries"][name] = {"ms": millis, "plan": scans}
            say(f"{millis:9.1f} ms  {name}: {'; '.join(scans)}", out)

        say("\n## First full sync of a new client (link.changes, 500 states a page)", out)
        cursor, pages, total_bytes, largest, times, states = None, 0, 0, 0, [], 0
        wire_bytes = 0
        sample_bytes = sample_gzip = 0
        parts: dict[str, int] = {}
        started = time.monotonic()
        with Memory(server.pid) as memory:
            while True:
                answer, size, seconds = api.call("link", {"method": "changes", "cursor": cursor, "limit": PAGE})
                pages += 1
                total_bytes += size
                wire_bytes += api.last_wire
                largest = max(largest, size)
                times.append(seconds)
                states += len(answer["states"])
                if pages % 10 == 1:
                    # One page in ten: what it is made of, and its size with gzip.
                    for name, size_of_part in page_parts(answer["states"]).items():
                        parts[name] = parts.get(name, 0) + size_of_part
                    sample_bytes += size
                    sample_gzip += len(gzip.compress(json.dumps(answer, separators=(",", ":")).encode(), 6))
                cursor = answer["cursor"]
                if not answer["hasMore"]:
                    break
        wall = time.monotonic() - started
        results["firstSync"] = {
            "pages": pages, "states": states, "megabytes": round(total_bytes / 1e6, 1),
            "wireMegabytes": round(wire_bytes / 1e6, 1),
            "largestPageKB": round(largest / 1e3), "seconds": round(wall, 1),
            "secondsWaitedFor429": round(api.waited, 1), "answers429": api.waits,
            "pageMedianMs": round(percentile(times, 0.5) * 1000),
            "pageP95Ms": round(percentile(times, 0.95) * 1000),
            "memoryPeakMiB": round(memory.peak / 1024),
        }
        for key, value in results["firstSync"].items():
            say(f"{key}: {value}", out)
        if states != arguments.links:
            raise RuntimeError(f"the first sync gave {states} states, not {arguments.links}")

        say("\n## What a sync page is made of (one page in ten)", out)
        parts["JSON of the page and the states"] = sample_bytes - sum(parts.values())
        results["pageParts"] = {name: round(100 * size_of_part / sample_bytes, 1) for name, size_of_part in parts.items()}
        for name, share in results["pageParts"].items():
            say(f"{share:5.1f} %  {name}", out)
        results["gzipPercent"] = round(100 * sample_gzip / sample_bytes, 1)
        say(f"With gzip at level 6, a page is {results['gzipPercent']} % of its size. "
            f"On the wire, the first sync is {results['firstSync']['wireMegabytes']} MB "
            f"of {results['firstSync']['megabytes']} MB of JSON.", out)

        say("\n## Single calls", out)
        when = time.strftime("%Y-%m-%dT%H:%M:%S.000Z", time.gmtime())
        calls: dict[str, float] = {}

        def timed(name: str, endpoint: str, body: dict) -> dict | list:
            answer, _, seconds = api.call(endpoint, body)
            calls[name] = round(seconds * 1000)
            say(f"{calls[name]:7d} ms  {name}", out)
            return answer

        timed("link.list, one page of 500", "link", {"method": "list", "cursor": None, "limit": PAGE})
        timed("link.save, 1 new link", "link", {"method": "save", "links": [link_data(0, when)]})
        answer = timed("link.changes after that one change", "link", {"method": "changes", "cursor": cursor, "limit": PAGE})
        if len(answer["states"]) != 1:
            raise RuntimeError("the change feed after one change did not give one state")
        timed(f"link.save, {BATCH} new links", "link", {"method": "save", "links": [link_data(i, when) for i in range(1, BATCH + 1)]})
        timed(f"link.save, the same {BATCH} links again", "link", {"method": "save", "links": [link_data(i, when) for i in range(1, BATCH + 1)]})
        value = json.dumps({"fields": {"id": "x", "summary": "s" * 900}, "highlights": []})
        timed(
            f"link.putAttributes, {BATCH} links", "link",
            {"method": "putAttributes", "updates": [
                {"normalizedUrl": f"https://load.example/new/{i}", "namespace": "goodlinks", "value": value}
                for i in range(1, BATCH + 1)
            ]},
        )
        results["calls"] = calls

        say("\n## link.find, first page of 50 (GH-97)", out)
        results["find"] = find_section(api, database, account, out)

        say("\n## The remote MCP tools (/mcp)", out)
        mcp_token = "atode_mt_" + secrets.token_urlsafe(32)[:43].ljust(43, "A")
        psql(database, mcp_session_sql(account, hashlib.sha256(mcp_token.encode()).hexdigest()))
        mcp: dict[str, dict] = {}
        with Memory(server.pid) as memory:
            for name, tool, tool_arguments in (
                ("search_links, a word of 1 in 7 titles", "search_links", {"query": "charlie", "limit": 20}),
                ("search_links, a word of one title", "search_links", {"query": "load link 74999 ", "limit": 20}),
                ("search_links, archived links too", "search_links", {"query": "charlie", "limit": 20, "include_archived": True}),
                ("list_links, unread", "list_links", {"state": "unread", "limit": 20}),
                ("search_links, a word of no link", "search_links", {"query": "zulu-not-there", "limit": 20}),
                ("get_link by URL", "get_link", {"ref_or_url": "https://load.example/a/75001"}),
                ("get_link by ref", "get_link",
                 {"ref_or_url": hashlib.sha256(b"https://load.example/a/75001").hexdigest()[:8]}),
                ("save_link, a new link", "save_link", {"url": "https://load.example/mcp/1", "title": "MCP load link"}),
            ):
                text, size, seconds = mcp_call(api.url, mcp_token, tool, tool_arguments)
                failed = '"isError":true' in text.replace(" ", "")
                mcp[name] = {"ms": round(seconds * 1000), "bytes": size, "error": failed}
                say(f"{mcp[name]['ms']:7d} ms  {size:8d} bytes  {name}{'  TOOL ERROR' if failed else ''}", out)
        results["mcp"] = mcp
        results["mcpMemoryPeakMiB"] = round(memory.peak / 1024)
        say(f"Server memory peak in the MCP calls: {results['mcpMemoryPeakMiB']} MiB.", out)
        results["memoryEndMiB"] = round(tree_rss_kb(server.pid) / 1024)
        say(f"\nServer memory: {results['memoryIdleMiB']} MiB idle, "
            f"{results['firstSync']['memoryPeakMiB']} MiB peak in the first sync, "
            f"{results['memoryEndMiB']} MiB at the end.", out)
        return results
    finally:
        if server is not None and server.poll() is None:
            os.killpg(server.pid, signal.SIGTERM)
            try:
                server.wait(timeout=20)
            except subprocess.TimeoutExpired:
                os.killpg(server.pid, signal.SIGKILL)
        if arguments.keep:
            say(f"The database {database} stays. Drop it with: docker exec {CONTAINER} dropdb --username postgres {database}", out)
        else:
            subprocess.run(
                ["docker", "exec", CONTAINER, "dropdb", "--username", "postgres", "--if-exists", "--force",
                 check_database_name(database)],
                check=False,
            )


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--links", type=int, default=150_000, help="the number of links (default 150000)")
    parser.add_argument("--keep", action="store_true", help="keep the database after the run")
    parser.add_argument("--env", action="append", default=[], metavar="NAME=VALUE",
                        help="one more environment variable of the server, such as ATODE_RATE_TOKEN=100000/60")
    parser.add_argument("--check", action="store_true",
                        help="fail when a number is over its limit, or a query that has an index reads the whole table")
    arguments = parser.parse_args(argv)
    evidence = ROOT / "build" / "evidence"
    evidence.mkdir(parents=True, exist_ok=True)
    with open(evidence / "load-links-output.txt", "w", encoding="utf-8") as out:
        try:
            results = run(arguments, out)
        except (RuntimeError, ValueError, subprocess.CalledProcessError) as error:
            say(f"FAILED: {error}", out)
            return 1
        found = problems(results) if arguments.check else []
        if arguments.check:
            say("\n## Check", out)
            for problem in found:
                say(f"FAIL {problem}", out)
            say("Load check FAILED." if found else "Load check passed.", out)
    (evidence / "load-links.json").write_text(json.dumps(results, indent=1) + "\n", encoding="utf-8")
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main())
