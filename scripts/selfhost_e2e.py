"""The GH-113 self-hosting E2E: GH113-AC3 to AC8, and GH168-AC1 to AC3. Run `mise run e2e:selfhost`.

It runs the shell blocks of docs/self-hosting.md that have an `e2e:` marker,
in new empty folders, with the released images. It needs Docker, Chrome, and
the network. Two flows run at the same time, each with its own Compose
project, port, and data:

- local: http://localhost, the first account, a link, backup, remove,
  restore, remove.
- https: a public name behind Caddy with the Caddyfile of the guide.

The differences from the guide are printed: the port, the test certificate,
and the source of the two files. By default they come from this checkout.
ATODE_SELFHOST_REMOTE=1 downloads them from GitHub, as the guide says.

Docker gets an empty configuration, so each pull is anonymous. The output
goes to build/evidence/gh113-selfhost-e2e-output.txt. It holds no invite,
token, or password.
"""

from __future__ import annotations

import json
import os
import re
import subprocess
import sys
import tempfile
import threading
import time
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
GUIDE = ROOT / "docs" / "self-hosting.md"
EVIDENCE = ROOT / "build" / "evidence" / "gh113-selfhost-e2e-output.txt"
REMOTE = "https://raw.githubusercontent.com/NakamaDevs/atode/main/"
# caddy:2.10-alpine (v2.10.2), built 2026-02-11.
CADDY = "caddy@sha256:4c6e91c6ed0e2fa03efd5b44747b625fec79bc9cd06ac5235a779726618e530d"
# The ZIP of the GitHub release, and the Chrome Web Store item (#168).
EXTENSIONS = {
    "GitHub": "hcmmleoimidfhekojfiemiehkocohfod",
    "Chrome Web Store": "demonegdocanclehldpdkjjfacaddibe",
}
LINK = "https://example.com/gh113"
lock = threading.Lock()
lines: list[str] = []


def say(text: str) -> None:
    with lock:
        print(text, flush=True)
        lines.append(text)


def blocks() -> dict[str, str]:
    """The marked blocks of the guide, by name, with no list indent."""
    found = re.findall(
        r"^( *)<!-- e2e: (\w+) -->\n *```\w+\n(.*?)\n *```$",
        GUIDE.read_text(encoding="utf-8"), re.MULTILINE | re.DOTALL,
    )
    return {name: re.sub(f"^{indent}", "", body, flags=re.MULTILINE) for indent, name, body in found}


class Flow:
    def __init__(self, name: str, port: int, folder: Path, env: dict[str, str]) -> None:
        self.name = name
        self.port = port
        self.folder = folder
        self.project = f"atode-gh113-{name}"
        self.env = {**env, "COMPOSE_PROJECT_NAME": self.project}
        self.guide = blocks()
        self.secrets: list[str] = []

    def say(self, text: str) -> None:
        for secret in self.secrets:
            text = text.replace(secret, "[redacted]")
        say(f"[{self.name}] {text}")

    def check(self, what: str, ok: bool) -> None:
        self.say(f"{'PASS' if ok else 'FAIL'} {what}")
        if not ok:
            raise RuntimeError(what)

    def run(self, args: list[str], env: dict[str, str] | None = None, cwd: Path | None = None) -> str:
        result = subprocess.run(
            args, cwd=cwd or self.folder, env={**self.env, **(env or {})},
            capture_output=True, text=True, check=False, timeout=300,
        )
        if result.returncode != 0:
            self.say((result.stdout + result.stderr)[-3000:])
            self.say(f"FAIL {args[0]}: exit {result.returncode}")
            raise RuntimeError(self.name)
        return result.stdout

    def step(self, name: str, env: dict[str, str] | None = None) -> str:
        """Runs the commands of one block of the guide."""
        source = REMOTE if os.environ.get("ATODE_SELFHOST_REMOTE") == "1" else f"file://{ROOT}/"
        script = self.guide[name].replace(REMOTE, source).replace("localhost:8080", f"localhost:{self.port}")
        started = time.monotonic()
        output = self.run(["sh", "-euc", script], env=env)
        self.say(f"guide step '{name}': exit 0, {time.monotonic() - started:.1f} s")
        return output

    def download(self) -> None:
        self.check("the folder is empty", not any(self.folder.iterdir()))
        self.step("download")
        self.folder /= "atode"
        self.check("the folder has two files", sorted(os.listdir(self.folder)) == [".env", "compose.yaml"])
        settings = self.folder / ".env"
        self.secrets.append(re.findall(r"^ATODE_DB_PASSWORD=(\w{64})$", settings.read_text(), re.MULTILINE)[0])
        with settings.open("a") as file:
            file.write(f"ATODE_PORT={self.port}\n")

    def sign_up(self, origin: str, rules: str = "", extensions: dict[str, str] | None = None) -> str:
        """Makes an account with the invite, and returns its token. Then it
        completes the sign-in of each of the [extensions]."""
        invite = self.step("invite").strip()
        self.secrets += [invite, invite.partition("#")[2]]
        self.check("the invite link has the public address", re.fullmatch(re.escape(origin) + r"/invite#[\w-]{43}", invite) is not None)
        file = self.folder / "token"
        file.touch(mode=0o600)
        extra = {"ATODE_INVITE": invite, "ATODE_TOKEN_FILE": str(file)}
        if rules:
            extra["ATODE_HOST_RULES"] = rules
        if extensions:
            extra["ATODE_SIGN_IN_EXTENSIONS"] = json.dumps(extensions)
        for line in self.run(["dart", "run", "bin/selfhost_sign_up.dart"], env=extra, cwd=ROOT / "e2e").splitlines():
            if line.startswith("PASS"):
                self.say(line)
        token = file.read_text()
        file.unlink()
        self.secrets.append(token)
        self.check("the server has one account", self.sql("SELECT count(*) FROM account") == "1")
        return token

    def sql(self, query: str) -> str:
        return self.run(["docker", "compose", "exec", "-T", "postgres", "psql", "-U", "atode", "-Atc", query]).strip()

    def listed(self, token: str) -> list[str]:
        request = urllib.request.Request(
            f"http://localhost:{self.port}/link",
            data=json.dumps({"method": "list", "cursor": None, "limit": 10, "build": "e2e/1.0.0"}).encode(),
            headers={"Content-Type": "application/json", "Authorization": f"Bearer {token}"},
        )
        with urllib.request.urlopen(request, timeout=30) as answer:
            return [link["url"] for link in json.loads(answer.read())["links"]]

    def authorize(self, extension: str) -> int:
        """The status of the sign-in page for an extension ID."""
        url = (
            f"http://localhost:{self.port}/oauth/authorize?response_type=code"
            f"&client_id=atode-chrome-extension&redirect_uri=https%3A%2F%2F{extension}.chromiumapp.org%2Foauth"
            f"&state=gh113&code_challenge={'A' * 43}&code_challenge_method=S256&label=E2E"
        )
        try:
            with urllib.request.urlopen(url, timeout=30) as answer:
                return answer.status
        except urllib.error.HTTPError as error:
            return error.code

    def left(self) -> str:
        label = f"label=com.docker.compose.project={self.project}"
        return "".join(
            self.run(["docker", *kind, "--quiet", "--filter", label])
            for kind in (["ps", "--all"], ["volume", "ls"], ["network", "ls"])
        )

    def clean(self) -> None:
        subprocess.run(["docker", "rm", "--force", f"{self.project}-caddy"], env=self.env, capture_output=True, check=False)
        if (self.folder / "compose.yaml").exists():
            subprocess.run(["docker", "compose", "down", "--volumes"], cwd=self.folder, env=self.env, capture_output=True, check=False)


def local(flow: Flow) -> None:
    flow.download()
    flow.step("start")
    token = flow.sign_up(f"http://localhost:{flow.port}", extensions=EXTENSIONS)
    flow.step("save", env={"ATODE_TOKEN": token})
    links = sorted(flow.listed(token))
    flow.check("GH113-AC4 the token lists both saved links", links == ["https://example.com/", LINK])
    for build, extension in EXTENSIONS.items():
        flow.check(f"GH113-AC7 the sign-in page opens for the {build} build", flow.authorize(extension) == 200)
    flow.check("GH168-AC3 another extension ID is refused", flow.authorize("a" * 32) == 400)
    flow.step("backup")
    dump = flow.folder / "atode.dump"
    flow.check(f"the backup is private and has {dump.stat().st_size} bytes", dump.stat().st_mode & 0o77 == 0)
    flow.step("remove")
    flow.check("GH113-AC8 no container, volume, or network is left", flow.left() == "")
    flow.step("restore")
    flow.step("start")
    flow.check("GH113-AC5 the same token lists the same links after the restore", sorted(flow.listed(token)) == links)
    flow.check("GH113-AC5 the passkey is in the restored database", flow.sql("SELECT count(*) FROM passkey") == "1")
    flow.step("remove")
    flow.check("GH113-AC8 no container, volume, or network is left", flow.left() == "")


def https(flow: Flow) -> None:
    flow.download()
    flow.step("https")
    # In this test, Caddy runs in a container and signs its own certificate.
    caddyfile = flow.guide["caddy"].replace("127.0.0.1:8080", f"host.docker.internal:{flow.port}\n  tls internal")
    (flow.folder / "Caddyfile").write_text(caddyfile + "\n")
    proxy = flow.port + 1
    flow.run([
        "docker", "run", "--detach", "--name", f"{flow.project}-caddy", "--add-host", "host.docker.internal:host-gateway",
        "--publish", f"127.0.0.1:{proxy}:443", "--volume", f"{flow.folder}/Caddyfile:/etc/caddy/Caddyfile:ro", CADDY,
    ])
    flow.step("start")
    token = flow.sign_up("https://atode.example.com", rules=f"MAP atode.example.com 127.0.0.1:{proxy}")
    flow.check("GH113-AC6 the link that came through HTTPS is on the server", flow.listed(token) == [LINK])
    flow.step("remove")
    flow.check("GH113-AC8 no container, volume, or network is left", flow.left() == "")


def main() -> int:
    git = subprocess.run(["git", "describe", "--always", "--dirty", "--abbrev=40", "--exclude", "*"], cwd=ROOT, capture_output=True, text=True, check=True)
    remote = os.environ.get("ATODE_SELFHOST_REMOTE") == "1"
    say("Atode GH-113 self-hosting E2E")
    say(f"date:   {time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime())}")
    say(f"commit: {git.stdout.strip()}")
    say(f"files:  {REMOTE if remote else 'this checkout'}")
    say("differences from the guide: another port; Caddy in a container with its own certificate")
    say("limit: the sign-in requests use the ID of the Chrome Web Store item; the Store build itself is not loaded (#168)")
    host = subprocess.run(["docker", "context", "inspect", "--format", "{{.Endpoints.docker.Host}}"], capture_output=True, text=True, check=True).stdout.strip()
    failed = False
    with tempfile.TemporaryDirectory(prefix="atode-gh113-") as name:
        base = Path(name).resolve()
        # No registry login: a new user has none. Only the plugins stay.
        config = base / "docker"
        config.mkdir()
        plugins = Path.home() / ".docker" / "cli-plugins"
        if plugins.exists():
            (config / "cli-plugins").symlink_to(plugins)
        env = {k: v for k, v in os.environ.items() if not k.startswith(("ATODE_", "COMPOSE_"))}
        env |= {"DOCKER_HOST": os.environ.get("DOCKER_HOST", host), "DOCKER_CONFIG": str(config)}
        flows = []
        for flow_name, port, scenario in (("local", 18113, local), ("https", 18115, https)):
            (base / flow_name).mkdir()
            flows.append((Flow(flow_name, port, base / flow_name, env), scenario))
        with ThreadPoolExecutor() as pool:
            jobs = [(flow, pool.submit(scenario, flow)) for flow, scenario in flows]
            for flow, job in jobs:
                try:
                    job.result()
                except Exception as error:  # noqa: BLE001 - each flow must clean up
                    failed = True
                    flow.say(f"FAIL {type(error).__name__}: {error}")
                    logs = subprocess.run(["docker", "compose", "logs", "--tail", "30"], cwd=flow.folder, env=flow.env, capture_output=True, text=True, check=False)
                    flow.say(logs.stdout[-3000:])
                finally:
                    flow.clean()
    say("RESULT: FAIL" if failed else "RESULT: PASS")
    EVIDENCE.parent.mkdir(parents=True, exist_ok=True)
    EVIDENCE.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return int(failed)


if __name__ == "__main__":
    sys.exit(main())
