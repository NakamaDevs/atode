"""Mobile app E2E on the iOS simulator (#19, GH19-AC1 to AC7; #21,
GH21-AC9 to AC11).

Builds the simulator zip (mise run mobile:package:ios), and checks:

1. GH19-AC7: the integration test calls the Swift host through Pigeon.
2. GH19-AC1: the zipped app installs with no team, and simctl lists its
   App Group container.
3. GH19-AC2, V2-AC12: Maestro shares a synthetic page from Safari to Atode;
   the extension writes one inbox file; the extension links no Flutter.
4. GH19-AC3, GH19-AC4, V2-AC13: a cold start saves the file once, deletes
   it, and moves a bad file to rejected/.
5. GH19-AC5: a second share while the app is in the background is saved
   on resume, in the same process.
6. GH21-AC9: a new install starts and shows the empty list (this check
   runs before the first share).
7. GH21-AC11: each page is in the store and in the list one time, also
   after a second share of the same page.
8. GH21-AC10: the links stay, with no change, after the app stops and
   starts again.
9. GH-85: a tap on a saved-link row opens its URL in Safari, the default
   browser of the simulator: Safari asks this script for the page again,
   and shows the page body that the app never shows.
10. GH-121: a swipe to the right on a saved-link row shows the installed
   browsers (Safari only on the simulator). On an http link the Safari
   button opens nothing and says that Safari opens only https links: iOS
   has no x-safari-http, and the app never changes http to https.
11. GH-121: on an https link the Safari button opens the unchanged https
   URL in Safari. The page has a self-signed certificate that this run
   makes; the simulator does not trust it, so Safari shows its warning
   page, and the TLS server counts the connection.

The simulator boots headless (`xcrun simctl boot`, no Simulator window)
when it is not booted, and shuts down at the end when this script booted
it. All data is synthetic: pages that this script serves on 127.0.0.1.
Output: build/evidence/mobile-ios-e2e-output.txt and the screenshots in
build/evidence/mobile-ios/.
"""

from __future__ import annotations

import datetime
import http.server
import json
import os
import secrets
import ssl
import subprocess
import sys
import tempfile
import threading
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
APP = ROOT / "apps" / "mobile"
FLOWS = APP / "maestro"
BUNDLE = "com.nakamadevs.atode"
# 0.1.0 had the provisional ID; on the simulator it is a second Atode item.
OLD_BUNDLE = "dev.nakamadevs.atode"
GROUP = "group.com.nakamadevs.atode"
DEVICE_NAME = os.environ.get("ATODE_IOS_DEVICE", "iPhone 18 Pro")
RUNTIME = os.environ.get("ATODE_IOS_RUNTIME", "iOS 27.2")
EVIDENCE = ROOT / "build" / "evidence"
SHOTS = EVIDENCE / "mobile-ios"
OUTPUT = EVIDENCE / "mobile-ios-e2e-output.txt"
# The row of app icons in the share sheet of the pinned device, as a share
# of the screen height (GH-19 spec, decision 9).
APP_ROW_Y = float(os.environ.get("ATODE_IOS_APP_ROW_Y", "0.75"))

_log_lines: list[str] = []


def log(line: str = "") -> None:
    print(line, flush=True)
    _log_lines.append(line)


class Failure(Exception):
    pass


def check(ok: bool, what: str) -> None:
    if not ok:
        raise Failure(what)
    log(f"  ok: {what}")


def run(*args: str, cwd: Path | None = None, check_exit: bool = True, timeout: float = 900) -> str:
    done = subprocess.run(args, cwd=cwd, capture_output=True, text=True, timeout=timeout)
    if check_exit and done.returncode != 0:
        tail = (done.stdout + done.stderr).strip()[-1500:]
        raise Failure(f"{' '.join(args[:5])} ... exited {done.returncode}:\n{tail}")
    return done.stdout


def simctl(*args: str, check_exit: bool = True) -> str:
    return run("xcrun", "simctl", *args, check_exit=check_exit)


def mise_env() -> dict[str, str]:
    env = dict(os.environ)
    env.update(
        MISE_EXEC_AUTO_INSTALL="false",
        FLUTTER_SUPPRESS_ANALYTICS="true",
        MAESTRO_CLI_NO_ANALYTICS="1",
        MAESTRO_CLI_ANALYSIS_NOTIFICATION_DISABLED="true",
    )
    return env


def in_app(*args: str, timeout: float = 900) -> str:
    done = subprocess.run(
        ["mise", "exec", "--", *args], cwd=APP, env=mise_env(), capture_output=True, text=True, timeout=timeout
    )
    if done.returncode != 0:
        tail = (done.stdout + done.stderr).strip()[-2000:]
        raise Failure(f"{' '.join(args[:4])} ... exited {done.returncode}:\n{tail}")
    return done.stdout


def maestro(device: str, flow: str, **env: str) -> None:
    args = ["maestro", "--device", device, "test"]
    for key, value in env.items():
        args += ["-e", f"{key}={value}"]
    in_app(*args, str(FLOWS / flow), timeout=300)


def screenshot(device: str, name: str) -> None:
    simctl("io", device, "screenshot", str(SHOTS / f"{name}.png"))
    log(f"  screenshot: build/evidence/mobile-ios/{name}.png")


def find_device() -> tuple[str, str]:
    data = json.loads(simctl("list", "devices", "available", "--json"))
    for runtime, devices in data["devices"].items():
        name = runtime.rsplit(".", 1)[-1].replace("iOS-", "iOS ").replace("-", ".")
        if name != RUNTIME:
            continue
        for device in devices:
            if device["name"] == DEVICE_NAME:
                return device["udid"], device["state"]
    raise Failure(f"no available {DEVICE_NAME} simulator with {RUNTIME}")


def group_folder(device: str) -> Path:
    return Path(simctl("get_app_container", device, BUNDLE, GROUP).strip())


LINK_PREFIX = "atode.link/"


def store_links(device: str) -> dict[str, dict]:
    """The links in the app's store, by URL. The store is in the app's
    data container, outside the App Group (GH-19 spec, decision 7).

    Since the bucket store (GH-77), each link is a line of a
    `bucket-<hex>.jsonl` file: `["atode.link/<url>", value]` stores a value
    and `["atode.link/<url>"]` removes it, and the last line of a key wins.
    A line that is not readable is left out, as the app does."""
    data = Path(simctl("get_app_container", device, BUNDLE, "data").strip())
    folder = data / "Library" / "Application Support" / "atode"
    links: dict[str, dict] = {}
    for bucket in sorted(folder.glob("bucket-*.jsonl")):
        for line in bucket.read_text().splitlines():
            try:
                change = json.loads(line)
            except json.JSONDecodeError:
                continue
            if not isinstance(change, list) or not change or not str(change[0]).startswith(LINK_PREFIX):
                continue
            url = change[0][len(LINK_PREFIX) :]
            if len(change) == 1:
                links.pop(url, None)
            else:
                links[url] = change[1]
    return links


def inbox_files(inbox: Path) -> list[Path]:
    if not inbox.is_dir():
        return []
    return sorted(p for p in inbox.iterdir() if p.is_file() and not p.name.startswith("."))


def wait_for(what: str, test, timeout: float = 30):
    deadline = time.monotonic() + timeout
    while True:
        value = test()
        if value:
            return value
        if time.monotonic() > deadline:
            raise Failure(f"timed out after {timeout:.0f}s: {what}")
        time.sleep(0.5)


def atode_point(device: str) -> str:
    """The point of the Atode item in the open share sheet.

    The share sheet's labels have the right x and a wrong y in the
    hierarchy, so x comes from the label and y from the pinned app row.
    """
    raw = in_app("maestro", "--device", device, "hierarchy", timeout=300)
    tree = json.loads(raw[raw.index("{") :])
    found: list[tuple[float, float, float, float]] = []
    width = 0.0

    def walk(node: dict) -> None:
        nonlocal width
        attrs = node.get("attributes", {})
        bounds = attrs.get("bounds", "")
        if bounds.startswith("[0,0]") and not width:
            right = bounds.split("][")[1].rstrip("]").split(",")
            width = float(right[0])
        label = attrs.get("text") or attrs.get("accessibilityText") or ""
        if label == "Atode" and attrs.get("resource-id") == "cellTitleLabel":
            left, right = bounds.strip("[]").split("][")
            x1, y1 = (float(v) for v in left.split(","))
            x2, y2 = (float(v) for v in right.split(","))
            found.append((x1, y1, x2, y2))
        for child in node.get("children", []):
            walk(child)

    walk(tree)
    if not found or not width:
        raise Failure("the share sheet has no Atode item")
    x1, _, x2, _ = found[0]
    return f"{round((x1 + x2) / 2 / width * 100)}%,{round(APP_ROW_Y * 100)}%"


def _try_point(device: str) -> str | None:
    try:
        return atode_point(device)
    except Failure:
        return None


class Pages(http.server.BaseHTTPRequestHandler):
    titles: dict[str, str] = {}
    # Each path that a browser asked for, in order (GH-85).
    hits: list[str] = []

    def do_GET(self) -> None:  # noqa: N802 (http.server name)
        Pages.hits.append(self.path)
        title = self.titles.get(self.path)
        if title is None:
            self.send_error(404)
            return
        body = (
            "<!doctype html><html><head><meta charset='utf-8'>"
            "<meta name='viewport' content='width=device-width'>"
            f"<title>{title}</title></head><body><h1>{title}</h1>"
            "<p>Synthetic page for the Atode iOS E2E.</p></body></html>"
        ).encode()
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        # GH-85 counts each load: Safari must not use a cached copy.
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args) -> None:
        pass


class TlsPages(http.server.ThreadingHTTPServer):
    """Pages over TLS with a self-signed certificate (GH-85). It counts
    each connection before the handshake: Safari refuses the certificate,
    so no request comes."""

    connections = 0
    context: ssl.SSLContext

    def get_request(self):
        sock, address = super().get_request()
        TlsPages.connections += 1
        return self.context.wrap_socket(sock, server_side=True), address

    def handle_error(self, request, client_address) -> None:
        pass


def tls_server(folder: Path) -> TlsPages:
    cert, key = folder / "cert.pem", folder / "key.pem"
    run(
        "openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "1",
        "-subj", "/CN=127.0.0.1", "-addext", "subjectAltName=IP:127.0.0.1",
        "-keyout", str(key), "-out", str(cert),
    )
    server = TlsPages(("127.0.0.1", 0), Pages)
    server.context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    server.context.load_cert_chain(cert, key)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    return server


def share_from_safari(device: str, url: str, title: str, shot: str) -> None:
    simctl("openurl", device, url)
    maestro(device, "ios_open_share_sheet.yaml", PAGE_TITLE=title)
    screenshot(device, shot)
    # The sheet can still fill in after the flow ends: read it again.
    point = wait_for("the Atode item in the share sheet", lambda: _try_point(device), timeout=20)
    log(f"  the Atode item is at {point}")
    maestro(device, "ios_tap_point.yaml", POINT=point)
    check(True, 'the extension showed "Saved to Atode" and closed')


def main() -> int:
    SHOTS.mkdir(parents=True, exist_ok=True)
    for old in SHOTS.glob("*.png"):
        old.unlink()
    token = secrets.token_hex(3)
    log(f"Atode mobile iOS E2E, {datetime.datetime.now(datetime.UTC):%Y-%m-%d %H:%M:%SZ}, run {token}")
    log(f"Commit: {run('git', 'rev-parse', '--short', 'HEAD', cwd=ROOT).strip()}")
    log(f"Xcode: {' '.join(run('xcodebuild', '-version').split())}")

    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Pages)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    base = f"http://127.0.0.1:{server.server_port}"
    first = (f"/ios-first-{token}.html", f"Synthetic iOS share {token} one")
    second = (f"/ios-second-{token}.html", f"Synthetic iOS share {token} two")
    Pages.titles = dict([first, second])

    device, state = find_device()
    booted_here = state != "Booted"
    try:
        log(f"Device: {DEVICE_NAME}, {RUNTIME} ({device})")
        if booted_here:
            log("Booting the simulator headless (simctl boot, no Simulator window) ...")
            simctl("boot", device)
        simctl("bootstatus", device, "-b")

        log("Building the simulator zip (mise run mobile:package:ios) ...")
        subprocess.run(["mise", "run", "mobile:package:ios"], cwd=ROOT, check=True)
        version = next(
            line.split(":", 1)[1].strip()
            for line in (APP / "pubspec.yaml").read_text().splitlines()
            if line.startswith("version:")
        )
        zipped = ROOT / "build" / "mobile" / f"atode-mobile-{version}-ios-simulator.zip"
        check(zipped.is_file(), f"{zipped.name} exists")

        log("GH19-AC7: the integration test on the simulator")
        simctl("uninstall", device, OLD_BUNDLE, check_exit=False)
        simctl("uninstall", device, BUNDLE, check_exit=False)
        out = in_app(
            "flutter", "test", "integration_test/ios_inbox_test.dart", "-d", device, "--suppress-analytics",
            timeout=300,
        )
        check("All tests passed!" in out, "integration_test/ios_inbox_test.dart passed")
        simctl("uninstall", device, BUNDLE, check_exit=False)

        log("GH19-AC1: the zipped app installs with no team")
        with tempfile.TemporaryDirectory() as unpacked:
            run("ditto", "-x", "-k", str(zipped), unpacked)
            bundle = Path(unpacked) / "Atode.app"
            linked = run("otool", "-L", str(bundle / "PlugIns/ShareExtension.appex/ShareExtension"))
            check("flutter" not in linked.lower(), "the extension binary links no Flutter framework")
            simctl("install", device, str(bundle))
        group = group_folder(device)
        check(group.is_dir(), f"simctl lists the {GROUP} container")
        inbox = group / "inbox"

        log("GH21-AC9: a new install starts and shows the empty list")
        simctl("launch", device, BUNDLE)
        maestro(device, "ios_app_empty.yaml")
        check(True, 'the app shows "No saved links yet."')
        check(store_links(device) == {}, "the store has no link")
        screenshot(device, "ios-0-first-start")
        simctl("terminate", device, BUNDLE, check_exit=False)

        log("GH19-AC2: share a page from Safari")
        share_from_safari(device, base + first[0], first[1], "ios-1-share-sheet")
        files = wait_for("one inbox file", lambda: inbox_files(inbox), timeout=20)
        check(len(files) == 1, "the extension wrote one inbox file")
        record = json.loads(files[0].read_text())
        log(f"  inbox file {files[0].name}: {json.dumps(record, sort_keys=True)}")
        check(record.get("v") == 1, "the file has v 1")
        check(record.get("url") == base + first[0], "the file has the page URL")
        check(record.get("subject") == first[1], "the file has the page title")
        screenshot(device, "ios-2-after-share")

        log("GH19-AC3, GH19-AC4: a cold start saves the file and rejects a bad one")
        bad = inbox / "BAD0BAD0-0000-4000-8000-000000000019.json"
        bad.write_text("{not json")
        simctl("terminate", device, BUNDLE, check_exit=False)
        pid = simctl("launch", device, BUNDLE).strip().rsplit(" ", 1)[-1]
        maestro(device, "ios_app_shows.yaml", STATUS="Saved", PAGE_TITLE=first[1])
        check(True, f'the app shows "Saved" and "{first[1]}"')
        wait_for("an empty inbox", lambda: not inbox_files(inbox), timeout=15)
        check(True, "the inbox file is gone")
        check((inbox / "rejected" / bad.name).is_file(), "the bad file is in rejected/")
        maestro(device, "ios_app_one_row.yaml", PAGE_TITLE=first[1])
        check(list(store_links(device)) == [base + first[0]], "the store has the page one time, and no other link")
        screenshot(device, "ios-3-app-saved")

        log("GH19-AC5: a share while the app is in the background is saved on resume")
        share_from_safari(device, base + second[0], second[1], "ios-4-second-share-sheet")
        wait_for("the second inbox file", lambda: inbox_files(inbox), timeout=20)
        check(len(inbox_files(inbox)) == 1, "the extension wrote one more inbox file")
        again = simctl("launch", device, BUNDLE).strip().rsplit(" ", 1)[-1]
        check(again == pid, f"the app resumed in the same process ({pid})")
        maestro(device, "ios_app_shows.yaml", STATUS="Saved", PAGE_TITLE=second[1])
        maestro(device, "ios_app_shows.yaml", STATUS="Saved", PAGE_TITLE=first[1])
        check(True, "the app shows both pages")
        wait_for("an empty inbox", lambda: not inbox_files(inbox), timeout=15)
        check(True, "the second inbox file is gone")
        screenshot(device, "ios-5-app-resumed")

        log("GH21-AC11: a second share of the same page saves nothing more")
        before = store_links(device)
        both = sorted([base + first[0], base + second[0]])
        check(sorted(before) == both, "the store has the two pages, each one time")
        share_from_safari(device, base + first[0], first[1], "ios-6-same-page-share-sheet")
        wait_for("the inbox file of the same page", lambda: inbox_files(inbox), timeout=20)
        check(len(inbox_files(inbox)) == 1, "the extension wrote one inbox file for the same page")
        again = simctl("launch", device, BUNDLE).strip().rsplit(" ", 1)[-1]
        check(again == pid, f"the app resumed in the same process ({pid})")
        maestro(device, "ios_app_shows.yaml", STATUS="Already saved", PAGE_TITLE=first[1])
        check(True, 'the app shows "Already saved"')
        wait_for("an empty inbox", lambda: not inbox_files(inbox), timeout=15)
        check(True, "the inbox file of the same page is gone")
        maestro(device, "ios_app_one_row.yaml", PAGE_TITLE=first[1])
        maestro(device, "ios_app_one_row.yaml", PAGE_TITLE=second[1])
        check(True, "the list has one row for each page")
        check(store_links(device) == before, "the store did not change")
        screenshot(device, "ios-7-already-saved")

        log("GH21-AC10: the links stay after the app stops and starts again")
        simctl("terminate", device, BUNDLE)
        wait_for(
            "the app to stop",
            lambda: BUNDLE not in simctl("spawn", device, "launchctl", "list"),
            timeout=15,
        )
        reopened = simctl("launch", device, BUNDLE).strip().rsplit(" ", 1)[-1]
        check(reopened != pid, f"the app started in a new process ({reopened}, not {pid})")
        maestro(device, "ios_app_one_row.yaml", PAGE_TITLE=first[1])
        maestro(device, "ios_app_one_row.yaml", PAGE_TITLE=second[1])
        check(True, "the list has one row for each page after the new start")
        check(store_links(device) == before, "the store is the same as before the stop")
        check(not inbox_files(inbox), "the inbox is empty")
        screenshot(device, "ios-8-app-reopened")

        log("GH-85: a tap on a saved-link row opens the link in Safari")
        loads = Pages.hits.count(first[0])
        maestro(device, "ios_open_link.yaml", PAGE_TITLE=first[1])
        check(
            Pages.hits.count(first[0]) > loads,
            f"Safari asked for {first[0]} again after the tap",
        )
        check(True, "Safari shows the synthetic page body, which the app never shows")
        check(store_links(device) == before, "the tap did not change the store")
        screenshot(device, "ios-9-link-opened-in-safari")

        log("GH-85: Safari on an http link opens nothing and says why")
        simctl("launch", device, BUNDLE)
        hits = len(Pages.hits)
        maestro(device, "ios_swipe_show_browsers.yaml", PAGE_TITLE=second[1])
        check(True, "the swipe shows the Safari button")
        screenshot(device, "ios-10-swipe-shows-browsers")
        maestro(device, "ios_safari_http_refused.yaml", PAGE_TITLE=second[1])
        check(True, 'the app says "Safari opens only https links from Atode"')
        check(True, "the app is still in front")
        check(len(Pages.hits) == hits, "no browser asked the http server for a page")
        check(store_links(device) == before, "the swipe did not change the store")
        screenshot(device, "ios-11-safari-http-refused")

        log("GH-85: Safari on an https link opens the unchanged https URL")
        with tempfile.TemporaryDirectory() as folder:
            tls = tls_server(Path(folder))
            try:
                https_url = f"https://127.0.0.1:{tls.server_port}/ios-tls-{token}.html"
                https_title = f"Synthetic iOS https {token}"
                inbox.mkdir(parents=True, exist_ok=True)
                (inbox / f"e2e-https-{token}.json").write_text(
                    json.dumps(
                        {
                            "v": 1,
                            "url": https_url,
                            "subject": https_title,
                            "at": datetime.datetime.now(datetime.UTC).isoformat(),
                        }
                    )
                )
                simctl("terminate", device, BUNDLE, check_exit=False)
                simctl("launch", device, BUNDLE)
                wait_for("an empty inbox", lambda: not inbox_files(inbox), timeout=15)
                check(https_url in store_links(device), f"the store has {https_url}, unchanged")
                connections = TlsPages.connections
                maestro(device, "ios_swipe_show_browsers.yaml", PAGE_TITLE=https_title)
                maestro(device, "ios_safari_https_opened.yaml")
                check(True, "Safari shows its warning page for the self-signed certificate")
                check(
                    TlsPages.connections > connections,
                    "Safari connected to the TLS server after the tap on the Safari button",
                )
                check(len(Pages.hits) == hits, "no browser asked the http server for a page")
                screenshot(device, "ios-12-safari-https-opened")
            finally:
                tls.shutdown()

        log("PASS: all iOS checks passed.")
        return 0
    except (Failure, subprocess.CalledProcessError, subprocess.TimeoutExpired) as error:
        log(f"FAIL: {error}")
        try:
            screenshot(device, "ios-failure")
        except Failure:
            pass
        return 1
    finally:
        server.shutdown()
        if booted_here:
            simctl("shutdown", device, check_exit=False)
            log("Shut down the simulator that this run booted.")
        OUTPUT.parent.mkdir(parents=True, exist_ok=True)
        OUTPUT.write_text("\n".join(_log_lines) + "\n")
        print(f"Wrote {OUTPUT.relative_to(ROOT)}")


if __name__ == "__main__":
    sys.exit(main())
