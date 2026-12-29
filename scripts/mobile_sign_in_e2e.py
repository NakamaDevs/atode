"""Android sign-in E2E against a local server and a stub GitHub (GH22-AC16).

Usage: python scripts/mobile_sign_in_e2e.py [--apk FILE]

It builds a test APK whose App Link names `127.0.0.1`, starts a local server
with a new database (e2e/bin/mobile_sync_server.dart), and creates a new
emulator for the run. Maestro does what the person does. The checks are:

1. GH22-AC11: with no verified App Link, there is no GitHub button.
2. GH22-AC21: a passkey sign-in in this build shows why it cannot work.
3. GH22-AC14: a closed browser stores nothing.
4. GH22-AC16: the GitHub sign-in through the App Link, a shared link on the
   server, the device in the device list, and Revoke.
5. GH22-AC15: the state, the code, the PKCE verifier, and the tokens of the
   run are in no line of the Android log.

The emulator cannot verify a local host, so the script sets the state of the
App Link with `pm set-app-links`. The browser of the image has no Auth Tab,
so this run proves the App Link way only.

A relay on this computer sits between the emulator and the server. It reads
the secrets of the run from the traffic, only to search the log for them. It
keeps them in memory, and this script never prints one.

All data is synthetic. Output: build/evidence/mobile-sign-in-output.txt and
the screenshots in build/evidence/mobile-sign-in/.
"""

from __future__ import annotations

import argparse
import datetime
import json
import re
import secrets
import shutil
import signal
import socket
import subprocess
import sys
import tempfile
import threading
import time
import urllib.parse
from pathlib import Path

import mobile_share_e2e as share
import mobile_sync_e2e as base
from mobile_sync_e2e import PACKAGE, Failure, check, log, run, wait_for

# Android takes an IP address as the host of an App Link, but not localhost.
HOST = "127.0.0.1"
LABEL = "Android app"
SHOTS = base.EVIDENCE / "mobile-sign-in"
CHROME = "com.android.chrome"
# Each secret of the hand-off, and how it looks on the wire.
SECRETS = {
    "state": rb"[?&]state=([A-Za-z0-9_%.~-]+)",
    "code": rb"[?&]code=([A-Za-z0-9_%.~-]+)",
    "PKCE verifier": rb"code_verifier=([A-Za-z0-9_%.~-]+)",
    "token": rb'"(?:access_token|refresh_token)"\s*:\s*"([^"]+)"',
}


def found_secrets(traffic: bytes) -> dict[str, set[str]]:
    """The secrets of each kind in [traffic], as sent and decoded."""
    found = {}
    for kind, pattern in SECRETS.items():
        raw = {value.decode() for value in re.findall(pattern, traffic)}
        found[kind] = raw | {urllib.parse.unquote(value) for value in raw}
    return found


def leaks(log_text: str, found: dict[str, set[str]]) -> list[str]:
    """The kinds of secret that [log_text] holds. Never a value."""
    return [kind for kind, values in found.items() if any(value in log_text for value in values)]


class Relay:
    """Passes TCP to [port] on this computer, and keeps what passes."""

    def __init__(self, port: int) -> None:
        self.target = port
        # One part for each direction of each connection, so that a secret in
        # two packets stays in one piece.
        self._parts: list[bytearray] = []
        self.listener = socket.create_server(("127.0.0.1", 0))
        self.port = self.listener.getsockname()[1]
        threading.Thread(target=self._accept, daemon=True).start()

    def traffic(self) -> bytes:
        """What passed until now, also in a connection that is still open."""
        return b"\n".join(bytes(part) for part in list(self._parts))

    def _accept(self) -> None:
        while True:
            try:
                client, _ = self.listener.accept()
            except OSError:
                return
            try:
                server = socket.create_connection(("127.0.0.1", self.target), timeout=10)
                server.settimeout(None)
            except OSError:
                client.close()
                continue
            for source, sink in ((client, server), (server, client)):
                threading.Thread(target=self._pass, args=(source, sink), daemon=True).start()

    def _pass(self, source: socket.socket, sink: socket.socket) -> None:
        kept = bytearray()
        self._parts.append(kept)
        try:
            while data := source.recv(65536):
                kept += data
                sink.sendall(data)
        except OSError:
            pass
        finally:
            for end in (source, sink):
                try:
                    end.shutdown(socket.SHUT_RDWR)
                except OSError:
                    pass

    def close(self) -> None:
        self.listener.close()


class Server(base.Server):
    """The local server with the stub GitHub."""

    def __init__(self, token_file: Path) -> None:
        self.process = subprocess.Popen(
            ["dart", "run", "e2e/bin/mobile_sync_server.dart", str(token_file), "github"],
            cwd=base.ROOT, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
        line = self.process.stdout.readline()
        if not line.startswith("{"):
            raise Failure("the local server did not start")
        info = json.loads(line)
        self.url, self.port, self.stub_port = info["url"], info["port"], info["stubPort"]
        token_file.unlink()


def build() -> Path:
    log(f"Building the test APK with the App Link host {HOST} ...")
    version = (base.APP / "pubspec.yaml").read_text().split("\nversion: ")[1].split()[0]
    run("mise", "exec", "--", "flutter", "build", "apk", "--release", "--build-name", version,
        "--suppress-analytics", "--android-project-arg", f"appLinkHost={HOST}",
        cwd=base.APP, env=base.mise_env())
    apk = base.ROOT / "build/mobile/atode-mobile-sign-in-e2e.apk"
    apk.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(base.APP / "build/app/outputs/flutter-apk/app-release.apk", apk)
    return apk


class Checks(share.Checks):
    def __init__(self, device: share.Emulator, server: Server, relay: Relay) -> None:
        super().__init__(device, SHOTS)
        self.server = server
        self.relay = relay

    def link_state(self) -> str:
        text = self.device.shell(f"pm get-app-links {PACKAGE}")
        match = re.search(rf"^\s*{re.escape(HOST)}: (\S+)", text, re.MULTILINE)
        return match.group(1) if match else "none"

    def settings_closed(self) -> None:
        self.close()
        self.open()

    def prepare(self) -> None:
        for port, target in ((self.server.port, self.relay.port), (self.server.stub_port, self.server.stub_port)):
            self.device.adb("reverse", f"tcp:{port}", f"tcp:{target}")
        # The first start of Chrome shows pages of its own, which hide the
        # sign-in page. Chrome reads this file only as the debug app.
        self.device.shell(f"am set-debug-app --persistent {CHROME}")
        self.device.shell("echo 'chrome --disable-fre --no-default-browser-check --no-first-run' "
                          "> /data/local/tmp/chrome-command-line")

    def hidden(self) -> None:
        log("GH22-AC11: no GitHub button without a verified App Link")
        log(f"  App Link state of {HOST}: {self.link_state()}")
        self.settings_closed()
        check(self.sees("sign_in_no_github.yaml"), "Settings shows the passkey and the token, and no GitHub button")
        self.screenshot("1-no-github-button")

    def passkey(self) -> None:
        log("GH22-AC21: a passkey sign-in in a build with a debug key")
        check(self.sees("sign_in_passkey.yaml", SERVER_URL=self.server.url,
                        EXPECT="This sign-in needs the app from Google Play.*"),
              "the app says that it needs the app from Google Play, and sync stays off")
        self.screenshot("2-passkey-message")

    def github(self) -> None:
        # 1 is STATE_SUCCESS: the state after a real check of the host.
        self.device.shell(f"pm set-app-links --package {PACKAGE} 1 {HOST}")
        check(self.link_state() == "verified", f"Android has the App Link of {HOST} as verified")
        self.settings_closed()
        log("GH22-AC14: the person closes the browser")
        check(self.sees("sign_in_github_open.yaml", SERVER_URL=self.server.url),
              "Settings shows the three ways, and the GitHub button opens the page of the server")
        self.screenshot("3-sign-in-page")
        check(self.sees("sign_in_github_cancel.yaml"), 'the app shows "You stopped the sign-in." and sync stays off')
        check(LABEL not in json.loads(self.server.ask("devices")), "the server has no device of the app")

        log("GH22-AC16: sign in with GitHub")
        self.settings_closed()
        check(self.sees("sign_in_github_open.yaml", SERVER_URL=self.server.url), "the browser shows the page again")
        check(self.sees("sign_in_github_allow.yaml"),
              'the redirect came back through the App Link, and the app shows "Signed in with GitHub as atode-e2e-owner"')
        self.screenshot("4-signed-in")
        check(json.loads(self.server.ask("devices")).count(LABEL) == 1,
              f'the device list of the web app has one "{LABEL}"')

        title, url = self.link("signed in")
        self.device.shell(share.send(title, url))
        wait_for("the shared link on the server", lambda: self.server.ask(f"has {url}") == "yes")
        check(True, "the device session synced a shared link")

        check(self.server.ask(f"revoke {LABEL}") == "ok", "the web app revoked the device")
        self.settings_closed()
        check(self.sees("sign_in_revoked.yaml", EXPECT="Sync failed: the server refused the token"),
              "the next sync says that the server refused the token")
        self.screenshot("5-revoked")

    def secrets(self) -> None:
        log("GH22-AC15: no secret in the Android log")
        found = found_secrets(self.relay.traffic())
        for kind, values in found.items():
            check(bool(values), f"the relay saw the {kind} of the run")
        text = self.device.adb("logcat", "-d", "-b", "all")
        check(PACKAGE in text and CHROME in text,
              f"the log has lines of the app and of the browser ({len(text.splitlines())} lines)")
        leaked = leaks(text, found)
        check(not leaked, f"no line holds the state, the code, the verifier, or a token {leaked or ''}".strip())


def main() -> int:
    parser = argparse.ArgumentParser(description="The Android sign-in E2E (#22).")
    parser.add_argument("--apk", type=Path, help="a test APK that this script built before")
    options = parser.parse_args()
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(143))
    shutil.rmtree(SHOTS, ignore_errors=True)
    SHOTS.mkdir(parents=True)
    device = share.Emulator()
    folder = Path(tempfile.mkdtemp(prefix="atode-sign-in-"))
    server = relay = checks = None
    passed = False
    try:
        apk = options.apk or build()
        log("Starting the local server and the stub GitHub ...")
        server = Server(folder / "token")
        relay = Relay(server.port)
        device.start()
        checks = Checks(device, server, relay)
        log("Atode Android sign-in E2E (#22)")
        log(f"date:     {datetime.datetime.now(datetime.UTC).strftime('%Y-%m-%dT%H:%M:%SZ')}")
        dirty = run("git", "-C", str(base.ROOT), "status", "--porcelain").strip()
        log(f"commit:   {run('git', '-C', str(base.ROOT), 'rev-parse', 'HEAD').strip()}"
            f"{' (with local changes)' if dirty else ''}")
        log(f"apk:      {apk.name}, App Link host {HOST}, debug key")
        log(f"emulator: {device.name}")
        chrome = re.search(r"versionName=(\S+)", device.shell(f"dumpsys package {CHROME}"))
        log(f"chrome:   {chrome.group(1) if chrome else 'not installed'}")
        log()
        device.adb("install", str(apk))
        # The log of the whole run must fit in the buffer.
        device.adb("logcat", "-G", "16M")
        device.adb("logcat", "-b", "all", "-c")
        checks.prepare()
        checks.hidden()
        checks.passkey()
        checks.github()
        checks.secrets()
        passed = True
        log("PASS: all sign-in checks passed.")
    except Exception as error:  # noqa: BLE001 - every failure ends the run
        log(f"FAILED: {error}")
        try:
            checks.screenshot("failure")
        except Exception:  # noqa: BLE001
            pass
    finally:
        device.stop()
        if relay:
            relay.close()
        if server:
            server.stop()
            log("The local server stopped and its database was dropped.")
        if checks:
            shutil.rmtree(checks.debug, ignore_errors=True)
        shutil.rmtree(folder, ignore_errors=True)
        (base.EVIDENCE / "mobile-sign-in-output.txt").write_text("\n".join(base._log_lines) + "\n")
    return 0 if passed else 1


if __name__ == "__main__":
    sys.exit(main())
