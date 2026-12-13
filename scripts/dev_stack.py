"""Run Atode's local development stack with Aspire (GH-35).

    python scripts/dev_stack.py start           # mise run dev
    python scripts/dev_stack.py status          # mise run dev:status
    python scripts/dev_stack.py stop [--reset]  # mise run dev:stop
    python scripts/dev_stack.py aspire <args>   # mise run dev:aspire -- logs server
    python scripts/dev_stack.py check           # mise run dev:check
    python scripts/dev_stack.py check --extension   # also GH35-AC7, needs Chrome
    python scripts/dev_stack.py package-ages    # after a change of the npm lockfile

`start` runs the AppHost in apphost/ in the background with
`aspire start --isolated`: Postgres, the web and admin builds, a stub GitHub,
and the server. The server listens on the fixed ports 8190 (API and web app)
and 8191 (admin site), or on `ATODE_DEV_PORT` and `ATODE_DEV_ADMIN_PORT`
(GH-48). `start` stops with a message when one of them is in use. The other
parts get free ports. `stop --reset` also removes the data volume of this
worktree.
`aspire` runs one Aspire CLI command for this stack with the telemetry off.
`check` proves the GH-35 and GH-48 criteria on two temporary worktrees and
writes build/evidence/dev-check-output.txt. It signs in to the admin site
through the stub GitHub, and signs in to the web app with a passkey in a
headless Chrome. With `--extension` it also builds the
extension and saves a link through it in a headless Chrome. `package-ages` asks the npm registry for
the publish date of each package in apphost/package-lock.json and writes
apphost/package-ages.json; it fails when a package is younger than 7 days.

Every Aspire process gets `TELEMETRY_OFF`, so no usage data goes to Microsoft
(GH35-AC3). The script never prints the API token, the Postgres password, or
the environment of a resource. It prints the dashboard URL, which holds a
login token, to the terminal only.

The script uses only the standard library. It needs `aspire`, `node`, `npm`,
`dart`, and `docker` on PATH, so run it through mise.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import secrets
import shutil
import signal
import socket
import ssl
import subprocess
import sys
import tempfile
import time
import tomllib
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

# GH35-AC3. The first two stop the usage data of the Aspire CLI and the
# dashboard. The third covers the .NET tools inside the Aspire bundle. The
# last stops the AppHost's look-up of newer Aspire versions.
TELEMETRY_OFF = {
    "ASPIRE_CLI_TELEMETRY_OPTOUT": "true",
    "ASPIRE_DASHBOARD_TELEMETRY_OPTOUT": "true",
    "DOTNET_CLI_TELEMETRY_OPTOUT": "1",
    "ASPIRE_VERSION_CHECK_DISABLED": "true",
}
# The dashboard takes OTLP over gRPC by default. This variable also turns on
# OTLP over HTTP, which the server uses for its traces (GH35-AC6).
OTLP_HTTP_VARIABLE = "ASPIRE_DASHBOARD_OTLP_HTTP_ENDPOINT_URL"
# The processes of a stack whose environment `check` must be able to read.
MUST_READ = ("aspire", "aspire-managed", "dcp", "Aspire.Dashboard")

OWNER_LOGIN = "atode-dev-owner"
RESOURCES = ("postgres", "atode", "web-build", "admin-build", "github", "server")
# The resources that run once and end (GH48-AC1).
BUILDS = ("web-build", "admin-build")
# The fixed ports of the server, those of config/development.yaml (GH48-AC5).
PORT_VARIABLES = (("ATODE_DEV_PORT", 8190), ("ATODE_DEV_ADMIN_PORT", 8191))
LOOPBACK = re.compile(r"^(127\.\d+\.\d+\.\d+|\[::1\]|localhost|\[::ffff:127\.\d+\.\d+\.\d+\])$")
SECRET_URL = re.compile(r"([?&]t=)[^&\s\"']+")


class StackError(Exception):
    """A failure with a message for the developer."""


# --- names, environment, and secrets ---------------------------------------


def stack_name(root: Path) -> str:
    """`atode-dev-<slug>-<hash>` for the worktree at [root] (GH35-AC5).

    The slug is the directory name. The hash comes from the whole path, so
    two worktrees with the same directory name get two names.
    """
    path = str(root.resolve())
    slug = re.sub(r"[^a-z0-9]+", "-", root.resolve().name.lower()).strip("-")[:32].strip("-")
    digest = hashlib.sha256(path.encode()).hexdigest()[:8]
    return f"atode-dev-{slug or 'root'}-{digest}"


def volume_name(root: Path) -> str:
    return f"{stack_name(root)}-postgres"


def stack_environment(root: Path, base: dict[str, str] | None = None) -> dict[str, str]:
    """The environment of every Aspire command, without the API token."""
    env = dict(os.environ if base is None else base)
    # A Git hook sets GIT_* variables. They must never reach a child that
    # runs git, such as scripts/web-build.sh.
    env = {k: v for k, v in env.items() if not k.startswith("GIT_")}
    env.update(TELEMETRY_OFF)
    env["ATODE_DEV_STACK"] = stack_name(root)
    return env


def api_token(root: Path) -> str:
    """The local API token of the worktree, made on first use (mode 600)."""
    path = root / "build" / "dev" / "api-token"
    if path.is_file():
        token = path.read_text(encoding="utf-8").strip()
        if re.fullmatch(r"[A-Za-z0-9_-]{32,}", token):
            return token
    path.parent.mkdir(parents=True, exist_ok=True)
    path.parent.chmod(0o700)
    token = secrets.token_urlsafe(32)
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as handle:
        handle.write(token + "\n")
    path.chmod(0o600)
    return token


def redact(text: str, secrets_: tuple[str, ...] = ()) -> str:
    """Removes the dashboard login token and each of [secrets_] from [text]."""
    text = SECRET_URL.sub(r"\1<redacted>", text)
    for secret in secrets_:
        if secret:
            text = text.replace(secret, "<redacted>")
    return text


# --- Aspire -----------------------------------------------------------------


def pinned_aspire_version(root: Path) -> str:
    config = tomllib.loads((root / "mise.toml").read_text(encoding="utf-8"))
    return config["tools"]["aspire"]


def aspire(
    root: Path,
    *args: str,
    with_token: bool = False,
    check: bool = True,
    timeout: float = 600,
    extra: dict[str, str] | None = None,
) -> subprocess.CompletedProcess[str]:
    """Runs `aspire` in the AppHost directory of [root] and captures it."""
    need("aspire")
    env = stack_environment(root)
    env.update(extra or {})
    if with_token:
        env["ATODE_DEV_API_TOKEN"] = api_token(root)
    result = subprocess.run(
        ["aspire", *args, "--nologo"],
        cwd=root / "apphost",
        env=env,
        capture_output=True,
        text=True,
        timeout=timeout,
        check=False,
    )
    if check and result.returncode != 0:
        output = redact(result.stdout + result.stderr).strip()
        raise StackError(f"`aspire {' '.join(args)}` failed ({result.returncode}):\n{output}")
    return result


def json_output(text: str) -> object:
    """The JSON value in [text]. The CLI can print a status line before it."""
    starts = [i for i in (text.find("{"), text.find("[")) if i >= 0]
    if not starts:
        return None
    return json.loads(text[min(starts) :])


def running(root: Path) -> dict | None:
    """The `aspire ps` entry of the stack of [root], or None."""
    # A failed `aspire ps` must not look like "does not run": `start` would
    # then start a second copy of the stack.
    listed = json_output(aspire(root, "ps", "--format", "json").stdout)
    apphost = (root / "apphost" / "apphost.mts").resolve()
    for entry in listed if isinstance(listed, list) else []:
        if Path(entry.get("appHostPath", "")).resolve() == apphost:
            return entry
    return None


def describe(root: Path) -> list[dict]:
    """The resources of the running stack. The result holds secrets."""
    data = json_output(aspire(root, "describe", "--format", "json").stdout)
    return data.get("resources", []) if isinstance(data, dict) else []


def summarize(resources: list[dict]) -> dict[str, dict]:
    """State, health, URL, port, and pid for each resource, with no secret."""
    summary: dict[str, dict] = {}
    for resource in resources:
        # The server also has the `admin` endpoint (#13); the `http` one is
        # the API and the web app.
        entries = resource.get("urls") or []
        named = [u.get("url", "") for u in entries if u.get("name") == "http"]
        urls = named or [u.get("url", "") for u in entries]
        url = urls[0] if urls else None
        admin = next((u.get("url") for u in entries if u.get("name") == "admin"), None)
        port = None
        if url:
            match = re.search(r":(\d+)(?:/|$)", url)
            port = int(match.group(1)) if match else None
        summary[resource.get("displayName") or resource.get("name", "")] = {
            "state": resource.get("state"),
            "health": resource.get("healthStatus"),
            "url": url,
            "port": port,
            "pid": (resource.get("properties") or {}).get("executable.pid"),
            "admin": admin,
        }
    return summary


def stack_problems(summary: dict[str, dict]) -> list[str]:
    """Why [summary] is not a healthy stack (GH35-AC2). Empty when it is."""
    problems = []
    for name in RESOURCES:
        entry = summary.get(name)
        if entry is None:
            problems.append(f"{name} is missing")
        elif name in BUILDS:
            if entry["state"] != "Finished":
                problems.append(f"{name} is {entry['state']}, not Finished")
        elif entry["state"] != "Running" or entry["health"] != "Healthy":
            problems.append(f"{name} is {entry['state']}/{entry['health']}, not Running/Healthy")
    return problems


# --- start, status, stop ----------------------------------------------------


def need(tool: str) -> None:
    if shutil.which(tool) is None:
        raise StackError(f"`{tool}` is not on PATH. Run this through mise: `mise install`, then `mise run dev`.")


def prepare(root: Path) -> None:
    """Checks the tools and installs the locked Dart and npm packages."""
    for tool in ("aspire", "node", "npm", "dart", "docker"):
        need(tool)
    env = stack_environment(root)
    version = subprocess.run(
        ["aspire", "--version"], env=env, capture_output=True, text=True, check=False
    ).stdout.strip()
    pinned = pinned_aspire_version(root)
    if version.split("+", 1)[0] != pinned:
        raise StackError(
            f"`aspire` on PATH is {version or 'unknown'}, not the pinned {pinned}. "
            "Run this through mise: `mise run dev`."
        )
    if subprocess.run(["docker", "info"], capture_output=True, check=False).returncode != 0:
        raise StackError("Docker is not running. Start OrbStack (or another Docker engine) first.")
    subprocess.run(["dart", "pub", "get", "--enforce-lockfile"], cwd=root, env=env, check=True, capture_output=True)
    apphost = root / "apphost"
    lock = apphost / "package-lock.json"
    installed = apphost / "node_modules" / ".package-lock.json"
    if not installed.is_file() or installed.stat().st_mtime < lock.stat().st_mtime:
        # `npm ci` installs exactly the lockfile. apphost/.npmrc turns off
        # install scripts, the audit request, and the npm update check.
        subprocess.run(["npm", "ci"], cwd=apphost, env=env, check=True, capture_output=True)


def free_port() -> int:
    """A TCP port that is free now on the loopback interface."""
    with socket.socket() as probe:
        probe.bind(("127.0.0.1", 0))
        return probe.getsockname()[1]


def stack_ports(env: dict[str, str]) -> tuple[int, int]:
    """The server port and the admin port of [env] (GH48-AC5)."""
    ports = []
    for name, default in PORT_VARIABLES:
        value = env.get(name, "").strip() or str(default)
        if not value.isdigit() or not 1024 <= int(value) <= 65535:
            raise StackError(f"{name} must be a port from 1024 to 65535, not {value!r}.")
        ports.append(int(value))
    if ports[0] == ports[1]:
        raise StackError(f"ATODE_DEV_ADMIN_PORT must differ from ATODE_DEV_PORT ({ports[0]}).")
    return ports[0], ports[1]


def port_in_use(port: int) -> bool:
    """True when a program accepts connections on [port] of the loopback interface."""
    for family, host in ((socket.AF_INET, "127.0.0.1"), (socket.AF_INET6, "::1")):
        with socket.socket(family, socket.SOCK_STREAM) as probe:
            probe.settimeout(1)
            try:
                if probe.connect_ex((host, port)) == 0:
                    return True
            except OSError:
                continue
    return False


def check_ports_free(ports: tuple[int, int]) -> None:
    """Stops the start when a port of the server is in use (GH48-AC6)."""
    busy = [(name, port) for (name, _), port in zip(PORT_VARIABLES, ports) if port_in_use(port)]
    if busy:
        named = "; ".join(f"Port {port} ({name}) is in use" for name, port in busy)
        raise StackError(
            f"{named}. Another worktree's stack or another program uses it. "
            "Stop that stack with `mise run dev:stop` in its worktree, or choose "
            "free ports: `ATODE_DEV_PORT=<port> ATODE_DEV_ADMIN_PORT=<port> mise run dev`."
        )


def start(root: Path) -> None:
    prepare(root)
    if running(root) is None:
        ports = stack_ports(dict(os.environ))
        # Before Aspire starts, so nothing is left to stop (GH48-AC6). A stack
        # that runs already keeps its ports (GH48-AC7).
        check_ports_free(ports)
        print(f"Starting the stack {stack_name(root)} ...", flush=True)
        extra = {
            OTLP_HTTP_VARIABLE: f"https://localhost:{free_port()}",
            **{name: str(port) for (name, _), port in zip(PORT_VARIABLES, ports)},
        }
        aspire(root, "start", "--isolated", "--non-interactive", "--format", "json", with_token=True, extra=extra)
    else:
        print("The stack of this worktree already runs.")
    waited = aspire(root, "wait", "server", "--timeout", "300", check=False)
    if waited.returncode != 0:
        tail = ""
        for name in (*BUILDS, "github", "server"):
            logs = aspire(root, "logs", name, "--tail", "25", check=False).stdout
            tail += f"\n--- {name} ---\n{redact(logs, (api_token(root),)).strip()}"
        raise StackError(f"The server did not become healthy.{tail}\nStop the stack with `mise run dev:stop`.")
    status(root)


def status(root: Path) -> None:
    entry = running(root)
    if entry is None:
        print(f"The stack {stack_name(root)} does not run. Start it with `mise run dev`.")
        return
    print("\n".join(status_lines(stack_name(root), entry, summarize(describe(root)))))


def status_lines(name: str, entry: dict, summary: dict[str, dict]) -> list[str]:
    """What `status` prints (GH48-AC11). It holds the dashboard login token."""
    lines = [f"Stack {name}"]
    for resource in RESOURCES:
        item = summary.get(resource, {})
        health = f" ({item['health']})" if item.get("health") else ""
        url = f"  {item['url']}" if item.get("url") else ""
        lines.append(f"  {resource:<11} {item.get('state', 'missing')}{health}{url}")
    server = summary.get("server", {})
    lines += [
        f"Server and web app: {server.get('url')}",
        f"Admin site: {server.get('admin')}",
        "Sign in to the admin site: the stub GitHub signs you in as atode-dev-owner.",
        "API token (extension options): build/dev/api-token",
        f"Data volume: {name}-postgres",
        # The login token in this URL opens the dashboard. Terminal only.
        f"Dashboard: {entry.get('dashboardUrl')}",
        "Stop with `mise run dev:stop`.",
    ]
    return lines


def stop(root: Path, reset: bool = False) -> None:
    if running(root) is not None:
        aspire(root, "stop", timeout=120)
        print(f"Stopped the stack {stack_name(root)}.")
    else:
        print(f"The stack {stack_name(root)} does not run.")
    if reset:
        volume = volume_name(root)
        # Docker removes the stopped container a moment after `aspire stop`.
        for _ in range(20):
            removed = subprocess.run(["docker", "volume", "rm", volume], capture_output=True, text=True, check=False)
            if "in use" not in removed.stderr.lower():
                break
            time.sleep(1)
        if removed.returncode == 0:
            print(f"Removed the data volume {volume}.")
        elif "no such volume" in removed.stderr.lower():
            print(f"There is no data volume {volume}.")
        else:
            raise StackError(f"Could not remove the data volume {volume}: {removed.stderr.strip()}")


# --- the checks of `check` --------------------------------------------------


def non_loopback_peers(lsof_output: str) -> list[str]:
    """The remote addresses in `lsof -nP -i` output that are off the machine.

    A listening socket has no peer, so it is not counted.
    """
    peers = []
    for line in lsof_output.splitlines()[1:]:
        fields = line.split()
        name = next((f for f in fields if "->" in f), None)
        if name is None:
            continue
        remote = name.split("->", 1)[1]
        host = remote.rsplit(":", 1)[0]
        if not LOOPBACK.match(host):
            peers.append(remote)
    return peers


def opt_outs_missing(process_environment: str) -> list[str] | None:
    """The opt-out variables that `ps eww` output does not hold as `true`.

    Returns None when the output holds no environment: a process that
    changes its title, such as npm, hides it. Its children still show it.
    """
    words = set(process_environment.split())
    if not any(word.startswith("PATH=") for word in words):
        return None
    return [name for name, value in TELEMETRY_OFF.items() if f"{name}={value}" not in words]


def aspire_processes(roots: list[Path]) -> dict[int, str]:
    """pid and short name of each live process of the stacks of [roots].

    These are the CLI, the AppHost server, Node, DCP, the dashboard, and the
    resources: every descendant of a CLI or AppHost process, and every
    process that DCP started for them.
    """
    listing = subprocess.run(
        ["ps", "-axo", "pid=,ppid=,command="], capture_output=True, text=True, check=True
    ).stdout
    table: dict[int, tuple[int, str]] = {}
    for line in listing.splitlines():
        parts = line.split(None, 2)
        if len(parts) == 3 and parts[0].isdigit() and parts[1].isdigit():
            table[int(parts[0])] = (int(parts[1]), parts[2])
    found: set[int] = set()
    for root in roots:
        entry = running(root)
        if entry:
            found.update(p for p in (entry.get("cliPid"), entry.get("appHostPid")) if p)
    changed = True
    while changed:
        changed = False
        for pid, (ppid, command) in table.items():
            if pid in found:
                continue
            monitored = re.findall(r"--(?:monitor|child) (\d+)", command)
            if ppid in found or any(int(m) in found for m in monitored):
                found.add(pid)
                changed = True
        # A DCP monitor names its child; the child belongs to the stack too.
        for pid in list(found):
            for child in re.findall(r"monitor-process --child (\d+)", table.get(pid, (0, ""))[1]):
                if int(child) in table and int(child) not in found:
                    found.add(int(child))
                    changed = True
    return {pid: Path(table[pid][1].split()[0]).name for pid in sorted(found) if pid in table}


def telemetry_findings(roots: list[Path]) -> tuple[int, int, list[str]]:
    """The number of processes, of readable environments, and each problem.

    It is a problem too when no process of a kind in MUST_READ shows its
    environment: the proof would then say nothing about that kind.
    """
    findings: list[str] = []
    count = readable = 0
    for number, root in enumerate(roots, start=1):
        processes = aspire_processes([root])
        count += len(processes)
        readable += _stack_findings(processes, number, findings)
    return count, readable, findings


def _stack_findings(processes: dict[int, str], number: int, findings: list[str]) -> int:
    """Adds the telemetry problems of one stack to [findings]."""
    readable = 0
    read_names: set[str] = set()
    for pid, name in processes.items():
        if not re.search(r"aspire|dcp|node|npm|Aspire|dotnet", name):
            continue  # a resource, such as the Dart server
        shown = subprocess.run(["ps", "eww", "-o", "command=", "-p", str(pid)], capture_output=True, text=True, check=False)
        if shown.returncode != 0:
            continue  # the process ended
        missing = opt_outs_missing(shown.stdout)
        if missing is None:
            continue
        readable += 1
        read_names.add(name)
        if missing:
            findings.append(f"{name} ({pid}) has no {', '.join(missing)}")
    for pid, name in processes.items():
        sockets = subprocess.run(["lsof", "-nP", "-a", "-p", str(pid), "-i"], capture_output=True, text=True, check=False)
        for peer in non_loopback_peers(sockets.stdout):
            findings.append(f"{name} ({pid}) has a connection to {peer}")
    for name in MUST_READ:
        if name not in read_names:
            findings.append(f"no {name} process of stack {number} showed its environment")
    return readable


def call_api(url: str, token: str | None, body: dict, query: str = "", cookie: str = "") -> tuple[int, str]:
    """POSTs [body] to the `link` endpoint. Returns the status and the text."""
    headers = {"Content-Type": "application/json"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    if cookie:
        headers["Cookie"] = cookie
    request = urllib.request.Request(f"{url}/link{query}", data=json.dumps(body).encode(), headers=headers)
    try:
        with urllib.request.urlopen(request, timeout=20) as response:
            return response.status, response.read().decode()
    except urllib.error.HTTPError as error:
        return error.code, error.read().decode(errors="replace")
    except OSError as error:
        return 0, type(error).__name__


def save_link(url: str, token: str, link: str) -> int:
    now = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.000Z")
    row = {"url": link, "normalizedUrl": link, "title": "Atode dev check", "savedAt": now, "tags": [], "favorite": False, "source": "manual"}
    return call_api(url, token, {"links": [row], "method": "save"})[0]


def has_link(url: str, token: str, link: str) -> bool | None:
    code, text = call_api(url, token, {"cursor": None, "limit": 500, "method": "list"})
    return None if code != 200 else f'"url":"{link}"' in text.replace(" ", "")


def clean_git(args: list[str], cwd: Path, home: Path) -> None:
    """Runs git with no GIT_* variable from the caller and a temporary HOME."""
    env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
    env.update(HOME=str(home), GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM="1", GIT_TERMINAL_PROMPT="0")
    subprocess.run(["git", *args], cwd=cwd, env=env, check=True, capture_output=True, text=True)


def copy_worktree(source: Path, target: Path, home: Path) -> None:
    """Makes a second worktree at [target] with the files of [source] as they are now."""
    clean_git(["worktree", "add", "--detach", "--quiet", str(target), "HEAD"], source, home)
    env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
    env.update(HOME=str(home), GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM="1")
    listed = subprocess.run(
        ["git", "ls-files", "-z", "--cached", "--others", "--exclude-standard"],
        cwd=source, env=env, check=True, capture_output=True,
    ).stdout.decode()
    for name in filter(None, listed.split("\0")):
        origin, copy = source / name, target / name
        if origin.is_symlink() or origin.is_file():
            copy.parent.mkdir(parents=True, exist_ok=True)
            if copy.is_symlink() or copy.exists():
                copy.unlink()
            shutil.copy2(origin, copy, follow_symlinks=False)
        elif copy.is_symlink() or copy.is_file():
            copy.unlink()  # deleted in the source worktree


class Report:
    def __init__(self, path: Path) -> None:
        self.path = path
        self.lines: list[str] = []
        self.failed = False
        self.secrets: list[str] = []

    def say(self, text: str) -> None:
        line = redact(text, tuple(self.secrets))
        self.lines.append(line)
        print(line, flush=True)

    def check(self, ok: bool, text: str) -> bool:
        self.say(f"{'PASS' if ok else 'FAIL'} {text}")
        self.failed = self.failed or not ok
        return ok

    def write(self) -> None:
        self.path.parent.mkdir(parents=True, exist_ok=True)
        self.path.write_text("\n".join(self.lines) + "\n", encoding="utf-8")


def script(worktree: Path, *args: str, ports: tuple[int, int] | None = None) -> subprocess.CompletedProcess[str]:
    """Runs this script's copy in [worktree], as `mise run dev` does there."""
    env = stack_environment(worktree)
    if ports:
        env.update({name: str(port) for (name, _), port in zip(PORT_VARIABLES, ports)})
    return subprocess.run(
        [sys.executable, "scripts/dev_stack.py", *args],
        cwd=worktree, env=env, capture_output=True, text=True, timeout=900, check=False,
    )


class _NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):  # noqa: ANN002, ANN003 - the urllib signature
        return None


def admin_sign_in(admin_url: str) -> tuple[int, str, list[str]]:
    """Signs in to the admin site through the stub GitHub (GH48-AC9).

    Follows the redirects by hand, because the cookies are `Secure` and
    Python's cookie jar does not send them over http. Returns the status and
    the body of `GET /admin/api/me`, and the cookie values, which are
    secrets.
    """
    opener = urllib.request.build_opener(_NoRedirect)
    cookies: dict[str, str] = {}
    url = f"{admin_url}/auth/github/start"
    for _ in range(8):
        request = urllib.request.Request(url, headers={"Cookie": "; ".join(f"{k}={v}" for k, v in cookies.items())})
        try:
            response = opener.open(request, timeout=20)
        except urllib.error.HTTPError as error:
            response = error
        for header in response.headers.get_all("Set-Cookie") or []:
            name, _, rest = header.partition("=")
            value = rest.split(";", 1)[0]
            if value:
                cookies[name.strip()] = value
            else:
                cookies.pop(name.strip(), None)
        location = response.headers.get("Location")
        response.read()
        if response.status not in (301, 302, 303, 307, 308) or not location:
            break
        url = urllib.parse.urljoin(url, location)
    request = urllib.request.Request(f"{admin_url}/admin/api/me", headers={"Cookie": "; ".join(f"{k}={v}" for k, v in cookies.items())})
    try:
        with opener.open(request, timeout=20) as response:
            return response.status, response.read().decode(), list(cookies.values())
    except urllib.error.HTTPError as error:
        return error.code, error.read().decode(errors="replace"), list(cookies.values())


def network_address() -> str | None:
    """A non-loopback IPv4 address of this computer, or None.

    A UDP `connect` sends no packet. It only picks the interface of the
    default route.
    """
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
        try:
            probe.connect(("192.0.2.1", 9))
            address = probe.getsockname()[0]
        except OSError:
            return None
    return None if address.startswith("127.") or address == "0.0.0.0" else address


def status_from(url: str) -> int:
    """The status of a GET of [url], with no redirect."""
    opener = urllib.request.build_opener(_NoRedirect)
    try:
        with opener.open(url, timeout=20) as response:
            return response.status
    except urllib.error.HTTPError as error:
        return error.code
    except OSError:
        return 0


def browser_sign_in(tree: Path, url: str, admin_url: str) -> subprocess.CompletedProcess[str]:
    """Signs in to the admin site and the web app in Chrome (GH48-AC10)."""
    env = stack_environment(tree)
    env.update(ATODE_DEV_SERVER_URL=url, ATODE_DEV_ADMIN_URL=admin_url)
    return subprocess.run(
        ["dart", "test", "acceptance/dev_stack_sign_in_test.dart", "--reporter", "expanded"],
        cwd=tree / "e2e", env=env, capture_output=True, text=True, timeout=600, check=False,
    )


def distinct_free_ports(count: int) -> list[int]:
    """[count] free loopback ports, none of them equal."""
    ports: list[int] = []
    while len(ports) < count:
        port = free_port()
        if port not in ports:
            ports.append(port)
    return ports


def docker_lines(*args: str) -> list[str]:
    result = subprocess.run(["docker", *args], capture_output=True, text=True, check=False)
    return [line for line in result.stdout.splitlines() if line.strip()]


def alive(pid: int | None) -> bool:
    if not pid:
        return False
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    except PermissionError:
        return True
    return True


def loopback_only(ports: str) -> bool:
    """True when each mapping of `docker ps` [ports] binds a loopback address."""
    mappings = [m.strip() for m in ports.split(",") if "->" in m]
    return bool(mappings) and all(m.startswith(("127.0.0.1:", "[::1]:")) for m in mappings)


def port_open(port: int | None) -> bool:
    if not port:
        return False
    with socket.socket() as probe:
        probe.settimeout(1)
        return probe.connect_ex(("127.0.0.1", port)) == 0


def call_spans(root: Path) -> list[dict]:
    """The spans of the server that the dashboard of [root] holds."""
    spans = json_output(aspire(root, "otel", "spans", "server", "--format", "json", check=False).stdout)
    return [s for s in spans if isinstance(s, dict)] if isinstance(spans, list) else []


def span_leaks(spans: list[dict], secrets_: list[str]) -> list[str]:
    """The forbidden words in the names and attributes of [spans] (GH35-AC6).

    The `dashboardUrl` of a span is the CLI's own link, so it is not read.
    """
    text = json.dumps([[span.get("name"), span.get("attributes")] for span in spans]).lower()
    words = [*(s.lower() for s in secrets_ if s), "bearer", "authorization", "cookie", "?"]
    return [("a secret" if word in map(str.lower, secrets_) else word) for word in words if word in text]


def eventually_value(read, seconds: float = 20) -> list[dict]:
    """The first result of [read] that holds a `link.list` span, or the last one."""
    deadline = time.monotonic() + seconds
    while True:
        value = read()
        if any(s.get("name") == "link.list" for s in value) or time.monotonic() > deadline:
            return value
        time.sleep(1)


def eventually(condition, seconds: float = 20) -> bool:
    """True when [condition] becomes true within [seconds]."""
    deadline = time.monotonic() + seconds
    while not condition():
        if time.monotonic() > deadline:
            return False
        time.sleep(0.5)
    return True


def extension_save(tree: Path, url: str) -> subprocess.CompletedProcess[str]:
    """Builds the extension in [tree] and saves a link through it (GH35-AC7)."""
    env = stack_environment(tree)
    built = subprocess.run(
        [sys.executable, "scripts/extension_build.py", "build"],
        cwd=tree, env=env, capture_output=True, text=True, timeout=600, check=False,
    )
    if built.returncode != 0:
        return built
    env["ATODE_DEV_SERVER_URL"] = url
    env["ATODE_DEV_API_TOKEN_FILE"] = str(tree / "build" / "dev" / "api-token")
    return subprocess.run(
        ["dart", "test", "acceptance/dev_stack_extension_test.dart", "--reporter", "expanded"],
        cwd=tree / "e2e", env=env, capture_output=True, text=True, timeout=600, check=False,
    )


def check(root: Path, extension: bool = False) -> int:  # noqa: C901 - one linear scenario
    """Proves GH35-AC2, AC3, AC5, AC6, AC9, and GH48-AC1 to AC10 on two worktrees.

    With [extension], also GH35-AC7.
    """
    for tool in ("aspire", "node", "npm", "dart", "docker", "git", "lsof"):
        need(tool)
    report = Report(root / "build" / "evidence" / "dev-check-output.txt")
    # A run that stops early must not leave the output of an earlier pass.
    report.path.unlink(missing_ok=True)

    def interrupt(signum: int, _frame: object) -> None:
        raise KeyboardInterrupt(f"signal {signum}")

    # A closed terminal or `kill` then also runs the cleanup below.
    for name in ("SIGTERM", "SIGHUP"):
        signal.signal(getattr(signal, name), interrupt)
    stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    report.say(f"Atode dev stack check, {stamp}, aspire {pinned_aspire_version(root)}")
    work = Path(tempfile.mkdtemp(prefix="atode-dev-check-")).resolve()
    home = work / "home"
    home.mkdir()
    first, second = work / "one" / "atode", work / "two" / "atode"
    trees = [first, second]
    try:
        for tree in trees:
            tree.parent.mkdir()
            copy_worktree(root, tree, home)
        names = [stack_name(tree) for tree in trees]
        report.check(names[0] != names[1], f"two worktrees with the same directory name get two stack names ({names[0]}, {names[1]})")

        # Each stack gets its own fixed ports (GH48-AC5).
        free = distinct_free_ports(4)
        ports = [(free[0], free[1]), (free[2], free[3])]
        tokens, summaries, entries = [], [], []
        for index, tree in enumerate(trees):
            if index == 1:
                # GH48-AC6: the ports of stack 1 are in use, so stack 2 does not start.
                refused = script(tree, "start", ports=ports[0])
                said = refused.stderr.strip().splitlines()[-1:] or ["(no message)"]
                report.check(
                    refused.returncode == 1 and f"Port {ports[0][0]} (ATODE_DEV_PORT) is in use" in refused.stderr and running(tree) is None,
                    f"GH48-AC6 stack 2 on the ports of stack 1 ends with {refused.returncode}, starts nothing, and says: {said[0][:300]}",
                )
            started = script(tree, "start", ports=ports[index])
            token = api_token(tree)
            tokens.append(token)
            report.secrets.append(token)
            if not report.check(started.returncode == 0, f"GH35-AC2 stack {index + 1}: `dev_stack.py start` ends with 0"):
                report.say(started.stdout[-3000:] + started.stderr[-3000:])
                return finish(report)
            summary = summarize(describe(tree))
            summaries.append(summary)
            entries.append(running(tree) or {})
            problems = stack_problems(summary)
            states = ", ".join(f"{n} {summary.get(n, {}).get('state')}" for n in RESOURCES)
            report.check(not problems, f"GH35-AC2 stack {index + 1}: {states}" + (f" ({'; '.join(problems)})" if problems else ""))

        urls = [s["server"]["url"] for s in summaries]
        admin_urls = [s["server"]["admin"] for s in summaries]
        for index, summary in enumerate(summaries):
            want = (f"http://localhost:{ports[index][0]}", f"http://localhost:{ports[index][1]}")
            report.check((urls[index], admin_urls[index]) == want, f"GH48-AC5 stack {index + 1}: the server is at {urls[index]} and the admin site at {admin_urls[index]}, the ports that the check chose")
            builds = ", ".join(f"{n} {summary.get(n, {}).get('state')}" for n in ("admin-build", "github"))
            report.check(summary.get("admin-build", {}).get("state") == "Finished" and summary.get("github", {}).get("state") == "Running", f"GH48-AC1 GH48-AC2 stack {index + 1}: {builds}")
        again = script(first, "start", ports=ports[0])
        report.check(again.returncode == 0 and "already runs" in again.stdout, f"GH48-AC7 stack 1: a second `dev_stack.py start` ends with {again.returncode} and does not refuse its own ports")
        lan = network_address()
        if lan is None:
            report.say("INFO GH48-AC14 did not run: this computer has no non-loopback IPv4 address.")
        else:
            answers = [status_from(f"http://{lan}:{port}{path}") for port in ports[0] for path in ("/", "/auth/github/start")]
            report.check(answers == [403] * 4, f"GH48-AC14 stack 1: the server and admin ports refuse a request through the network address of this computer ({', '.join(map(str, answers))})")
        for index, admin_url in enumerate(admin_urls):
            code, body, cookie_values = admin_sign_in(admin_url)
            report.secrets.extend(cookie_values)
            login = (json.loads(body).get("githubLogin") if code == 200 else None)
            report.check(code == 200 and login == OWNER_LOGIN, f"GH48-AC9 stack {index + 1}: a sign-in through the stub GitHub opens the admin site ({code}, {login})")
        ran = browser_sign_in(first, urls[0], admin_urls[0])
        lines = [line.strip() for line in ran.stdout.splitlines() if line.startswith("GH48-AC10") or "tests passed" in line]
        report.check(ran.returncode == 0, "GH48-AC10 stack 1: Chrome signs in to the admin site, makes an invite, and signs in to the web app with a passkey")
        report.say("\n".join(f"  {line}" for line in (lines if ran.returncode == 0 else (ran.stdout + ran.stderr).splitlines()[-40:])))
        for index, url in enumerate(urls):
            with urllib.request.urlopen(f"{url}/", timeout=20) as page:
                body = page.read().decode(errors="replace")
            report.check("<title>Atode</title>" in body, f"GH35-AC2 stack {index + 1}: the server serves the web app at {url}")
            code = call_api(url, None, {"cursor": None, "limit": 1, "method": "list"})[0]
            report.check(code == 401, f"stack {index + 1}: list with no token is refused ({code})")

        for index, tree in enumerate(trees):
            logs = json_output(aspire(tree, "logs", "server", "--format", "json").stdout) or {}
            lines = [entry.get("content", "") for entry in logs.get("logs", [])]
            web = next((line for line in lines if "Web app:" in line), None)
            shown = web.replace(str(tree), "<worktree>") if web else "no `Web app:` line"
            report.check(web is not None, f"GH35-AC6 stack {index + 1}: the dashboard data holds the server log ({len(lines)} lines; \"{shown.strip()}\")")
        dashboards = [entry.get("dashboardUrl", "") for entry in entries]
        for index, dashboard in enumerate(dashboards):
            report.secrets.extend(re.findall(r"[?&]t=([^&\s]+)", dashboard))
            code = 0
            try:
                # The dashboard uses the local Aspire development certificate,
                # which Python does not trust. The request stays on localhost.
                context = ssl.create_default_context()
                context.check_hostname = False
                context.verify_mode = ssl.CERT_NONE
                with urllib.request.urlopen(dashboard, timeout=20, context=context) as page:
                    code = page.status
            except OSError as error:
                report.say(f"INFO dashboard request: {type(error).__name__}")
            report.check(code == 200, f"GH35-AC6 stack {index + 1}: the dashboard answers ({code})")

        def port(summary: dict, name: str) -> int | None:
            return summary.get(name, {}).get("port")

        dashboard_ports = [re.search(r":(\d+)/", d).group(1) if re.search(r":(\d+)/", d) else None for d in dashboards]
        for name, pair in (
            ("Postgres", [port(s, "postgres") for s in summaries]),
            ("server", [port(s, "server") for s in summaries]),
            ("dashboard", dashboard_ports),
        ):
            report.check(None not in pair and pair[0] != pair[1], f"GH35-AC5 the two stacks use different {name} ports ({pair[0]}, {pair[1]})")
        volumes = [volume_name(tree) for tree in trees]
        existing = docker_lines("volume", "ls", "--format", "{{.Name}}")
        report.check(all(v in existing for v in volumes) and volumes[0] != volumes[1], f"GH35-AC5 each stack has its own data volume ({volumes[0]}, {volumes[1]})")
        for index, volume in enumerate(volumes):
            users = docker_lines("ps", "--filter", f"volume={volume}", "--format", "{{.Image}} {{.Ports}}")
            report.check(len(users) == 1 and loopback_only(users[0].split(" ", 1)[-1]), f"stack {index + 1}: one Postgres container uses {volume}, on the loopback interface only")

        count, readable, findings = telemetry_findings(trees)
        report.check(not findings, f"GH35-AC3 {count} processes of the two stacks: the {readable} Aspire processes with a readable environment have the {len(TELEMETRY_OFF)} opt-out variables, and no process has a connection off the machine" + (f" ({'; '.join(findings)})" if findings else ""))

        links = [f"https://atode-dev-check.example/{stamp}/{n}" for n in ("one", "two")]
        for index in (0, 1):
            code = save_link(urls[index], tokens[index], links[index])
            report.check(code == 200, f"stack {index + 1}: save with its token works ({code})")
        for index in (0, 1):
            other = 1 - index
            report.check(has_link(urls[index], tokens[index], links[index]) is True, f"GH35-AC5 stack {index + 1} holds its own link")
            report.check(has_link(urls[index], tokens[index], links[other]) is False, f"GH35-AC5 stack {index + 1} does not hold the link of stack {other + 1}")
        code = call_api(urls[0], tokens[1], {"cursor": None, "limit": 1, "method": "list"})[0]
        report.check(code == 401, f"GH35-AC5 stack 1 refuses the token of stack 2 ({code})")

        planted = ["dev-check-query-value", "dev-check-cookie-value"]
        for index, tree in enumerate(trees):
            # One call with a query and a cookie, so the leak check below reads real input.
            code = call_api(urls[index], tokens[index], {"cursor": None, "limit": 1, "method": "list"}, query=f"?state={planted[0]}", cookie=f"atode_session={planted[1]}")[0]
            report.check(code == 200, f"stack {index + 1}: list with a query and a cookie works ({code})")
            time.sleep(2)  # the server sends its spans once each second
            spans = eventually_value(lambda tree=tree: call_spans(tree))
            names = sorted({span.get("name", "") for span in spans})
            listed = [s for s in spans if s.get("name") == "link.list" and s.get("attributes", {}).get("rpc.method") == "list"]
            report.check(bool(listed), f"GH35-AC6 stack {index + 1}: the dashboard holds a trace of link.list from the server ({len(spans)} spans: {', '.join(names)})")
            report.check(not span_leaks(spans, [*tokens, *planted]), f"GH35-AC6 stack {index + 1}: no span holds a token, a header, a cookie, or a query")

        if extension:
            ran = extension_save(first, urls[0])
            tests = [line for line in ran.stdout.splitlines() if "GH35-AC7" in line or "tests passed" in line]
            report.check(ran.returncode == 0, "GH35-AC7 the extension in a headless Chrome saves a link, and the server of stack 1 lists it")
            report.say("\n".join(f"  {line.strip()}" for line in (tests[-2:] if ran.returncode == 0 else (ran.stdout + ran.stderr).splitlines()[-40:])))
        else:
            report.say("INFO GH35-AC7 (the extension save) did not run. Use `check --extension`.")

        # Stop and start stack 1: the named volume keeps its data.
        server_pid = summaries[0]["server"]["pid"]
        stopped = script(first, "stop")
        report.check(stopped.returncode == 0 and running(first) is None, "GH35-AC9 stack 1: `dev_stack.py stop` ends with 0 and `aspire ps` no longer lists it")
        # Docker removes the container a moment after `aspire stop` returns.
        report.check(bool(server_pid) and eventually(lambda: not alive(server_pid)), f"GH35-AC9 stack 1: the server process ({server_pid}) is gone")
        report.check(eventually(lambda: not port_open(summaries[0]["server"]["port"])), "GH35-AC9 stack 1: nothing listens on its server port")
        report.check(
            eventually(lambda: not docker_lines("ps", "--all", "--filter", f"volume={volumes[0]}", "--format", "{{.ID}}")),
            "GH35-AC9 stack 1: its Postgres container is gone",
        )
        report.check(volumes[0] in docker_lines("volume", "ls", "--format", "{{.Name}}"), "GH35-AC9 stack 1: its data volume stays")
        report.check(running(second) is not None and has_link(urls[1], tokens[1], links[1]) is True, "GH35-AC5 stack 2 still runs and holds its link")
        again = script(first, "start", ports=ports[0])
        if report.check(again.returncode == 0, "GH35-AC5 stack 1 starts again"):
            server = summarize(describe(first))["server"]
            url = server["url"]
            report.check((url, server["admin"]) == (urls[0], admin_urls[0]), f"GH48-AC8 stack 1 keeps its URLs after the restart ({url}, {server['admin']})")
            report.check(has_link(url, tokens[0], links[0]) is True, f"GH35-AC5 stack 1 still holds its link after the restart (now at {url})")
        count, readable, findings = telemetry_findings(trees)
        report.check(not findings, f"GH35-AC3 second sample, {count} processes ({readable} readable): no telemetry finding" + (f" ({'; '.join(findings)})" if findings else ""))

        # The end state is part of the result: both stacks stop, and
        # `--reset` removes both volumes.
        pids = aspire_processes(trees)
        for index, tree in enumerate(trees):
            ended = script(tree, "stop", "--reset")
            report.check(ended.returncode == 0 and running(tree) is None, f"GH35-AC9 stack {index + 1}: `dev_stack.py stop --reset` ends with 0")
        report.check(len(pids) >= 8 and eventually(lambda: not any(alive(pid) for pid in pids)), f"GH35-AC9 none of the {len(pids)} processes of the two stacks stays")
        left = [v for v in docker_lines("volume", "ls", "--format", "{{.Name}}") if v in volumes]
        report.check(not left, "GH35-AC9 `--reset` removed both data volumes" + (f" (left: {', '.join(left)})" if left else ""))
        return finish(report)
    finally:
        # The fallback for a run that stopped early. Each step runs even
        # when an earlier one fails.
        for name in ("SIGINT", "SIGTERM", "SIGHUP"):
            signal.signal(getattr(signal, name), signal.SIG_IGN)
        problems = []
        for tree in trees:
            try:
                if (tree / "scripts" / "dev_stack.py").is_file():
                    script(tree, "stop", "--reset")
                if tree.exists():
                    # No `git worktree prune`: it would also drop the owner's stale records.
                    clean_git(["worktree", "remove", "--force", str(tree)], root, home)
            except (subprocess.SubprocessError, OSError) as error:
                problems.append(f"{tree}: {type(error).__name__}")
        shutil.rmtree(work, ignore_errors=True)
        problems += [f"volume {v}" for v in docker_lines("volume", "ls", "--format", "{{.Name}}") if v in {volume_name(t) for t in trees}]
        if problems:
            print(f"WARNING the cleanup left: {', '.join(problems)}. See docs/development.md.", file=sys.stderr)


def finish(report: Report) -> int:
    report.say("Dev stack check failed." if report.failed else "Dev stack check passed.")
    report.write()
    text = report.path.read_text(encoding="utf-8")
    if any(secret and secret in text for secret in report.secrets):
        report.path.unlink()
        print("FAIL the evidence file held a secret; it is removed.", file=sys.stderr)
        return 1
    return 1 if report.failed else 0


# --- the 7-day quarantine of the npm packages (GH35-AC1) --------------------

QUARANTINE_DAYS = 7


def locked_packages(root: Path) -> dict[str, dict]:
    """`name@version` to the lockfile entry, for each package in the lockfile."""
    lock = json.loads((root / "apphost" / "package-lock.json").read_text(encoding="utf-8"))
    packages = {}
    for path, entry in lock["packages"].items():
        if path:
            name = path.rsplit("node_modules/", 1)[1]
            packages[f"{name}@{entry['version']}"] = entry
    return packages


def young_packages(ages: dict) -> list[str]:
    """The packages of [ages] published less than 7 days before `checked_on`."""
    checked = datetime.fromisoformat(ages["checked_on"]).date()
    return sorted(
        f"{package} ({published})"
        for package, published in ages["packages"].items()
        if (checked - datetime.fromisoformat(published).date()).days < QUARANTINE_DAYS
    )


def package_ages(root: Path) -> int:
    """Writes apphost/package-ages.json from the npm registry."""
    published = {}
    for package in sorted(locked_packages(root)):
        name, version = package.rsplit("@", 1)
        with urllib.request.urlopen(f"https://registry.npmjs.org/{name.replace('/', '%2F')}", timeout=30) as response:
            published[package] = json.load(response)["time"][version][:10]
    ages = {"checked_on": datetime.now(timezone.utc).strftime("%Y-%m-%d"), "packages": published}
    young = young_packages(ages)
    if young:
        print(f"dev_stack.py: inside the {QUARANTINE_DAYS}-day quarantine: {', '.join(young)}", file=sys.stderr)
        return 1
    (root / "apphost" / "package-ages.json").write_text(json.dumps(ages, indent=2) + "\n", encoding="utf-8")
    print(f"Wrote apphost/package-ages.json: {len(published)} packages, the newest from {max(published.values())}.")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Atode's local development stack (Aspire).")
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("start")
    commands.add_parser("status")
    commands.add_parser("stop").add_argument("--reset", action="store_true", help="also remove the data volume")
    commands.add_parser("check").add_argument("--extension", action="store_true", help="also save a link through the extension (needs Chrome)")
    commands.add_parser("aspire").add_argument("arguments", nargs=argparse.REMAINDER)
    commands.add_parser("package-ages")
    args = parser.parse_args(argv)
    try:
        if args.command == "start":
            start(ROOT)
        elif args.command == "status":
            status(ROOT)
        elif args.command == "stop":
            stop(ROOT, reset=args.reset)
        elif args.command == "package-ages":
            return package_ages(ROOT)
        elif args.command == "aspire":
            need("aspire")
            if not args.arguments:
                raise StackError("Give an Aspire command: `mise run dev:aspire -- logs server`.")
            arguments = [a for a in args.arguments if a != "--"]
            # The output goes to the terminal as it is. `describe` shows secrets.
            return subprocess.run(["aspire", *arguments], cwd=ROOT / "apphost", env=stack_environment(ROOT), check=False).returncode
        else:
            return check(ROOT, extension=args.extension)
    except StackError as error:
        print(f"dev_stack.py: {error}", file=sys.stderr)
        return 1
    except subprocess.CalledProcessError as error:
        output = (error.stderr or error.stdout or b"")
        output = output.decode(errors="replace") if isinstance(output, bytes) else output
        print(f"dev_stack.py: `{' '.join(map(str, error.cmd))}` failed:\n{redact(output).strip()}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
