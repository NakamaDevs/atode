"""Run `sentry local`, the local error view, and prove that it sends nothing out (GH-36).

    python scripts/sentry_local.py serve     # mise run sentry-local
    python scripts/sentry_local.py egress    # mise run sentry-local:egress (GH36-AC1)
    python scripts/sentry_local.py probe <seconds> opt-out|control   # inside the egress container

`serve` starts the pinned Sentry CLI v4 receiver on 127.0.0.1 with its
telemetry and update check off, and prints each event in the terminal. It
hides every line that names the hosted viewer: owner decision of 2026-12-11,
events are read in the terminal only.

`egress` runs the linux-x64 binary twice in a container with no network: a
control run with the CLI defaults, which must try to reach the network, and
a run with the opt-outs, which must not. A logging DNS server on loopback
answers every name with 127.0.0.2, and listeners there record every connect.

The script uses only the standard library.
"""

from __future__ import annotations

import datetime as dt
import hashlib
import json
import os
import shutil
import signal
import socket
import struct
import subprocess
import sys
import threading
import time
import tomllib
import urllib.request
from collections.abc import Mapping
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

# Sentry CLI v4 from getsentry/toolkit. 4.0.0 is the first v4 release that
# was 7 days old: npm publish 2026-12-04T06:38:15Z. Pinned on 2026-12-12.
PINNED_VERSION = "4.0.0"
RELEASED_AT = dt.datetime(2026, 12, 4, 6, 38, 15, tzinfo=dt.UTC)
PINNED_AT = dt.datetime(2026, 12, 12, 5, 0, tzinfo=dt.UTC)
LINUX_X64_SHA256 = "c7b98a6de3fbe85fc3ed7cda85f9f4cc72e2ddeee386679bd9a437cdb834f3dd"
TOOL = "github:getsentry/toolkit"

DEFAULT_PORT = 8969
OPT_OUTS = {"SENTRY_CLI_NO_TELEMETRY": "1", "DO_NOT_TRACK": "1", "SENTRY_CLI_NO_UPDATE_CHECK": "1"}
HOSTED_VIEWER = "local.sentry.dev"

# python:3.14.6-trixie, pushed 2026-08-05 (outside the 7-day quarantine).
# The same Python as mise.toml. The index digest covers linux/amd64. Not
# the slim image: the CLI binary needs libatomic.so.1, which slim lacks.
EGRESS_IMAGE = "python:3.14.6-trixie@sha256:7655aadf4ac71023baa42d7e1430a61d2ca80798af2ffb71c3533baafe68695b"
FAKE_ADDRESS = "127.0.0.2"
PROBE_MESSAGE = "GH36 egress probe"
RESULT_PREFIX = "PROBE-RESULT "


# --- serve (GH36-AC3) -------------------------------------------------------


def port_from(environment: Mapping[str, str]) -> int:
    raw = environment.get("ATODE_SENTRY_LOCAL_PORT", str(DEFAULT_PORT))
    if not raw.isdigit() or not 1 <= int(raw) <= 65535:
        raise ValueError(f"ATODE_SENTRY_LOCAL_PORT must be from 1 to 65535, not {raw!r}.")
    return int(raw)


def serve_command(port: int) -> list[str]:
    """The receiver on loopback only. Never `--open`: that opens the hosted viewer."""
    return ["sentry", "local", "serve", "--host", "127.0.0.1", "--port", str(port)]


def cli_environment(environment: Mapping[str, str]) -> dict[str, str]:
    """[environment] with the CLI's telemetry and update check off."""
    return {**environment, **OPT_OUTS}


def visible(line: str) -> str | None:
    """[line], or None when it names the hosted viewer."""
    return None if HOSTED_VIEWER in line.lower() else line


def installed_version(environment: Mapping[str, str]) -> str | None:
    if shutil.which("sentry", path=environment.get("PATH")) is None:
        return None
    result = subprocess.run(
        ["sentry", "--version"], env=dict(environment), capture_output=True, text=True, check=False
    )
    return result.stdout.strip() or None


def serve() -> int:
    try:
        port = port_from(os.environ)
    except ValueError as error:
        print(error, file=sys.stderr)
        return 2
    environment = cli_environment(os.environ)
    version = installed_version(environment)
    if version != PINNED_VERSION:
        print(
            f"sentry {PINNED_VERSION} is not on PATH (found {version!r}). Run `mise install`.",
            file=sys.stderr,
        )
        return 1
    print(f"sentry local {version} on http://127.0.0.1:{port}. Telemetry and update checks are off.")
    print("Events print here. Do not open the hosted viewer (#36). Stop with Ctrl-C.", flush=True)
    process = subprocess.Popen(
        serve_command(port),
        env=environment,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        bufsize=1,
    )
    try:
        assert process.stdout is not None
        for line in process.stdout:
            shown = visible(line.rstrip("\n"))
            if shown is not None:
                print(shown, flush=True)
    except KeyboardInterrupt:
        process.send_signal(signal.SIGINT)
    return process.wait()


# --- egress probe, inside the container (GH36-AC1) --------------------------


def dns_reply(packet: bytes) -> tuple[str | None, bytes | None]:
    """The name of a DNS query and a reply: A gets 127.0.0.2, others get nothing."""
    try:
        ident, _flags, qdcount = struct.unpack("!HHH", packet[:6])
        if qdcount != 1:
            return None, None
        labels, offset = [], 12
        while packet[offset] != 0:
            length = packet[offset]
            labels.append(packet[offset + 1 : offset + 1 + length].decode("ascii"))
            offset += 1 + length
        question = packet[12 : offset + 5]
        qtype, _qclass = struct.unpack("!HH", packet[offset + 1 : offset + 5])
    except (struct.error, IndexError, UnicodeDecodeError):
        return None, None
    name = ".".join(labels)
    answers = 1 if qtype == 1 else 0
    reply = struct.pack("!HHHHHH", ident, 0x8180, 1, answers, 0, 0) + question
    if answers:
        reply += b"\xc0\x0c" + struct.pack("!HHIH", 1, 1, 60, 4) + socket.inet_aton(FAKE_ADDRESS)
    return name, reply


def probe_environment(opt_out: bool) -> dict[str, str]:
    base = {"PATH": "/usr/local/bin:/usr/bin:/bin", "HOME": "/tmp/probe-home", "TERM": "dumb"}
    return {**base, **OPT_OUTS} if opt_out else base


def _test_envelope(port: int) -> bytes:
    event = json.dumps(
        {
            "event_id": "36" * 16,
            "platform": "python",
            "level": "error",
            "logger": "gh36_egress",
            "exception": {"values": [{"type": "ProbeError", "value": PROBE_MESSAGE}]},
        }
    )
    header = json.dumps({"event_id": "36" * 16, "dsn": f"http://atode@127.0.0.1:{port}/0"})
    item = json.dumps({"type": "event", "length": len(event.encode())})
    return f"{header}\n{item}\n{event}\n".encode()


def probe(seconds: int, opt_out: bool) -> int:
    """Run inside the container: DNS and connect logging around one CLI run."""
    Path("/etc/resolv.conf").write_text("nameserver 127.0.0.1\n", encoding="ascii")
    names: list[str] = []
    connects: list[str] = []
    lock = threading.Lock()

    dns = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    dns.bind(("127.0.0.1", 53))

    def answer() -> None:
        while True:
            packet, peer = dns.recvfrom(4096)
            name, reply = dns_reply(packet)
            if name is not None and reply is not None:
                with lock:
                    names.append(name)
                dns.sendto(reply, peer)

    def listen(port: int) -> None:
        server = socket.create_server((FAKE_ADDRESS, port))
        while True:
            connection, _ = server.accept()
            with lock:
                connects.append(f"{FAKE_ADDRESS}:{port}")
            connection.close()

    threading.Thread(target=answer, daemon=True).start()
    for port in (80, 443):
        threading.Thread(target=listen, args=(port,), daemon=True).start()

    log = Path("/tmp/sentry-output.txt")
    with log.open("w", encoding="utf-8") as output:
        process = subprocess.Popen(
            ["/sentry", "local", "serve", "--host", "127.0.0.1", "--port", str(DEFAULT_PORT)],
            env=probe_environment(opt_out),
            stdout=output,
            stderr=subprocess.STDOUT,
        )
        opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
        base = f"http://127.0.0.1:{DEFAULT_PORT}"
        for _ in range(60):
            try:
                opener.open(f"{base}/health", timeout=1).read()
                break
            except OSError:
                time.sleep(1)
        request = urllib.request.Request(
            f"{base}/api/0/envelope/",
            data=_test_envelope(DEFAULT_PORT),
            headers={"Content-Type": "text/plain"},
            method="POST",
        )
        try:
            opener.open(request, timeout=5).read()
        except OSError as error:
            print(f"probe: the test envelope failed: {error}", file=sys.stderr)
        time.sleep(seconds)
        process.send_signal(signal.SIGINT)
        try:
            process.wait(timeout=15)
        except subprocess.TimeoutExpired:
            process.kill()
            process.wait()
        time.sleep(2)
    text = log.read_text(encoding="utf-8", errors="replace")
    print(text)
    with lock:
        result = {"names": sorted(set(names)), "connects": sorted(set(connects)), "received": PROBE_MESSAGE in text}
    print(RESULT_PREFIX + json.dumps(result, sort_keys=True), flush=True)
    return 0


# --- egress check on the host (GH36-AC1) -----------------------------------


def container_command(binary: Path, scripts: Path, seconds: int, opt_out: bool) -> list[str]:
    return [
        "docker", "run", "--rm",
        "--network", "none",
        "--platform", "linux/amd64",
        "--volume", f"{binary}:/sentry:ro",
        "--volume", f"{scripts}:/probe:ro",
        EGRESS_IMAGE,
        "python", "-I", "/probe/sentry_local.py", "probe", str(seconds),
        "opt-out" if opt_out else "control",
    ]  # fmt: skip


def verdict(control: Mapping[str, object], checked: Mapping[str, object]) -> list[str]:
    """The problems of an egress run. No problem means GH36-AC1 passes."""
    problems = []
    if not control.get("names") and not control.get("connects"):
        problems.append("The control run made no lookup and no connect: the test cannot see egress.")
    for name in checked.get("names", []) or []:
        problems.append(f"With the opt-outs, the CLI looked up {name}.")
    for target in checked.get("connects", []) or []:
        problems.append(f"With the opt-outs, the CLI connected to {target}.")
    if not checked.get("received"):
        problems.append("With the opt-outs, the CLI did not print the test event.")
    return problems


def linux_lock_entry() -> dict[str, str]:
    """The mise.lock entry of the pinned linux-x64 binary."""
    lock = tomllib.loads((ROOT / "mise.lock").read_text(encoding="utf-8"))
    for entry in lock["tools"][TOOL]:
        if entry["version"] == PINNED_VERSION and "platforms.linux-x64" in entry:
            return entry["platforms.linux-x64"]
    raise SystemExit(f"mise.lock has no linux-x64 entry for {TOOL}@{PINNED_VERSION}.")


def linux_binary() -> Path:
    """The pinned linux-x64 binary from mise.lock, downloaded once and checked."""
    url = linux_lock_entry()["url"]
    target = ROOT / "build" / "sentry-cli" / f"sentry-linux-x64-{PINNED_VERSION}"
    if not target.is_file() or hashlib.sha256(target.read_bytes()).hexdigest() != LINUX_X64_SHA256:
        target.parent.mkdir(parents=True, exist_ok=True)
        print(f"Downloading {url}", flush=True)
        with urllib.request.urlopen(url, timeout=600) as response:
            data = response.read()
        digest = hashlib.sha256(data).hexdigest()
        if digest != LINUX_X64_SHA256:
            raise SystemExit(f"Checksum mismatch for {url}: {digest}")
        target.write_bytes(data)
    target.chmod(0o755)
    return target


def _run_probe(binary: Path, seconds: int, opt_out: bool) -> tuple[str, dict[str, object]]:
    result = subprocess.run(
        container_command(binary, ROOT / "scripts", seconds, opt_out),
        capture_output=True,
        text=True,
        check=False,
        timeout=seconds + 300,
    )
    output = result.stdout + result.stderr
    for line in reversed(output.splitlines()):
        if line.startswith(RESULT_PREFIX):
            return output, json.loads(line[len(RESULT_PREFIX) :])
    raise SystemExit(f"The probe gave no result (exit {result.returncode}):\n{output}")


def egress() -> int:
    seconds = int(os.environ.get("ATODE_EGRESS_SECONDS", "360"))
    control_seconds = int(os.environ.get("ATODE_EGRESS_CONTROL_SECONDS", "90"))
    binary = linux_binary()
    print(f"Control run ({control_seconds} s, CLI defaults)...", flush=True)
    control_output, control = _run_probe(binary, control_seconds, opt_out=False)
    print(f"Checked run ({seconds} s, opt-outs on)...", flush=True)
    checked_output, checked = _run_probe(binary, seconds, opt_out=True)
    problems = verdict(control, checked)
    commit = subprocess.run(["git", "rev-parse", "HEAD"], cwd=ROOT, capture_output=True, text=True).stdout.strip()
    report = "\n".join(
        [
            "Atode sentry local egress check (GH36-AC1)",
            f"date:     {dt.datetime.now(dt.UTC).isoformat(timespec='seconds')}",
            f"commit:   {commit}",
            f"cli:      sentry {PINNED_VERSION} linux-x64 sha256:{LINUX_X64_SHA256}",
            f"image:    {EGRESS_IMAGE}",
            f"control:  {control_seconds} s, no opt-out: {json.dumps(control, sort_keys=True)}",
            f"checked:  {seconds} s, opt-outs {sorted(OPT_OUTS)}: {json.dumps(checked, sort_keys=True)}",
            f"result:   {'PASS' if not problems else 'FAIL'}",
            *problems,
            "",
            "--- control run output ---",
            control_output.strip(),
            "",
            "--- checked run output ---",
            checked_output.strip(),
            "",
        ]
    )
    out = ROOT / "build" / "evidence" / "sentry-local-egress.txt"
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(report, encoding="utf-8")
    print("\n".join(report.splitlines()[:9 + len(problems)]))
    print(f"Wrote {out.relative_to(ROOT)}")
    return 1 if problems else 0


def main(argv: list[str]) -> int:
    if argv == ["serve"]:
        return serve()
    if argv == ["egress"]:
        return egress()
    if len(argv) == 3 and argv[0] == "probe" and argv[1].isdigit() and argv[2] in ("opt-out", "control"):
        return probe(int(argv[1]), opt_out=argv[2] == "opt-out")
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
