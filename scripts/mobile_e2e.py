"""Mobile app E2E on the Android emulator (#18, GH18-AC1 to AC3).

Builds the release APK (mise run mobile:package), installs it on the
emulator, and checks:

1. GH18-AC1, V2-AC9: a cold ACTION_SEND saves the link once.
2. GH18-AC2, V2-AC10: a warm ACTION_SEND arrives through onNewIntent and
   saves once; a rotation and a start from the recent apps save nothing more.
3. GH18-AC3, V2-AC8, V2-AC11: with the emulator in airplane mode, a share
   from the Chrome share sheet saves the page.

The emulator starts headless when no device is connected, and stops at the
end when this script started it. All data is synthetic: links on
atode-e2e.example and a page that this script serves on localhost through
adb reverse. Output: build/evidence/mobile-e2e-output.txt and the screenshots
in build/evidence/mobile/.
"""

from __future__ import annotations

import datetime
import hashlib
import http.server
import json
import os
import secrets
import shutil
import subprocess
import sys
import threading
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PACKAGE = "com.nakamadevs.atode"
OLD_PACKAGE = "dev.nakamadevs.atode"
ACTIVITY = f"{PACKAGE}/.MainActivity"
AVD = os.environ.get("ATODE_MOBILE_AVD", "Pixel_9_API_35")
EVIDENCE = ROOT / "build" / "evidence"
SHOTS = EVIDENCE / "mobile"
OUTPUT = EVIDENCE / "mobile-e2e-output.txt"
FLAG_NEW_TASK = 0x10000000
FLAG_LAUNCHED_FROM_HISTORY = 0x00100000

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


def adb_path() -> str:
    sdk = os.environ.get("ANDROID_HOME") or str(Path.home() / "Library/Android/sdk")
    candidate = Path(sdk) / "platform-tools" / "adb"
    return str(candidate) if candidate.exists() else (shutil.which("adb") or "adb")


ADB = adb_path()


def run(*args: str, check_exit: bool = True, timeout: float = 600) -> str:
    done = subprocess.run(args, capture_output=True, text=True, timeout=timeout)
    if check_exit and done.returncode != 0:
        raise Failure(f"{' '.join(args[:4])} ... exited {done.returncode}: {done.stderr.strip()[-400:]}")
    return done.stdout


def adb(*args: str, check_exit: bool = True) -> str:
    return run(ADB, *args, check_exit=check_exit)


def android(*args: str, check_exit: bool = True) -> str:
    # Agents always pass --no-metrics to Android CLI (V2 spec, Q4).
    return run("android", "--no-metrics", *args, check_exit=check_exit)


def pause(seconds: float) -> None:
    time.sleep(seconds)


def layout() -> list[dict]:
    raw = android("layout", "--flat", check_exit=False)
    start = raw.find("[")
    try:
        return json.loads(raw[start:]) if start >= 0 else []
    except json.JSONDecodeError:
        return []


def nodes(package: str) -> list[dict]:
    return [node for window in layout() if window.get("package") == package for node in window.get("content", [])]


def app_labels() -> list[str]:
    return [n["content-desc"] for n in nodes(PACKAGE) if n.get("content-desc")]


def rows(labels: list[str]) -> list[str]:
    # A row of the list reads "<title>\n<host>\n<state>".
    return [label for label in labels if "\n" in label]


def wait_for(what: str, test, timeout: float = 30):
    end = time.monotonic() + timeout
    last = None
    while time.monotonic() < end:
        last = test()
        if last:
            return last
        pause(1)
    raise Failure(f"timed out waiting for {what}")


def screenshot(name: str) -> None:
    path = SHOTS / f"{name}.png"
    android("screen", "capture", f"--output={path}")
    log(f"  screenshot: build/evidence/mobile/{name}.png")


def share(text: str, flags: int = FLAG_NEW_TASK) -> None:
    adb(
        "shell", "am", "start", "-W", "-a", "android.intent.action.SEND", "-t", "text/plain",
        "-f", str(flags), "--es", "android.intent.extra.TEXT", f"'{text}'", "-n", ACTIVITY,
    )


def log_count(marker: str) -> int:
    return adb("logcat", "-d", "-s", "Atode").count(marker)


def tap_center(node: dict) -> None:
    x, y = node["center"].strip("[]").split(",")
    adb("shell", "input", "tap", x, y)


class Page(http.server.BaseHTTPRequestHandler):
    title = ""

    def do_GET(self) -> None:  # noqa: N802 (http.server name)
        body = (
            "<!DOCTYPE html><html><head><meta charset='utf-8'>"
            "<meta name='viewport' content='width=device-width'>"
            f"<title>{self.title}</title></head><body><h1>Synthetic page</h1>"
            "<p>Test data for the Atode mobile E2E.</p></body></html>"
        ).encode()
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args) -> None:
        pass


def device_ready() -> bool:
    return "\tdevice" in adb("devices", check_exit=False)


def main() -> int:
    run_id = secrets.token_hex(4)
    base = f"https://atode-e2e.example/mobile/{run_id}"
    EVIDENCE.mkdir(parents=True, exist_ok=True)
    if SHOTS.exists():
        shutil.rmtree(SHOTS)
    SHOTS.mkdir(parents=True)

    started_emulator = False
    server = None
    failed: str | None = None
    try:
        log("Building the release APK (mise run mobile:package) ...")
        subprocess.run(["mise", "run", "mobile:package"], cwd=ROOT, check=True)
        version = (ROOT / "apps/mobile/pubspec.yaml").read_text().split("\nversion: ")[1].split()[0]
        apk = ROOT / "build" / "mobile" / f"atode-mobile-{version}.apk"

        if not device_ready():
            log(f"Starting the emulator {AVD} headless ...")
            android("emulator", "start", "--headless", AVD)
            started_emulator = True
        commit = run("git", "-C", str(ROOT), "rev-parse", "HEAD").strip()
        dirty = run("git", "-C", str(ROOT), "status", "--porcelain").strip()
        log("Atode mobile E2E run (GH18-AC1 to AC3)")
        log(f"date:     {datetime.datetime.now(datetime.UTC).strftime('%Y-%m-%dT%H:%M:%SZ')}")
        log(f"commit:   {commit}{' (with local changes)' if dirty else ''}")
        log(f"emulator: {AVD}, Android {adb('shell', 'getprop', 'ro.build.version.release').strip()}, "
            f"{adb('shell', 'getprop', 'ro.product.cpu.abi').strip()}")
        log(f"chrome:   {adb('shell', 'dumpsys', 'package', 'com.android.chrome').split('versionName=')[1].split()[0]}")
        log(f"apk:      {apk.name}, sha256 {hashlib.sha256(apk.read_bytes()).hexdigest()}")
        log(f"run:      {run_id}")
        log()

        adb("uninstall", PACKAGE, check_exit=False)
        # 0.1.0 had the provisional ID; it is a second Atode share target.
        adb("uninstall", OLD_PACKAGE, check_exit=False)
        adb("install", "-r", str(apk))
        adb("shell", "cmd", "connectivity", "airplane-mode", "disable")
        adb("shell", "settings", "put", "system", "accelerometer_rotation", "0")
        adb("shell", "settings", "put", "system", "user_rotation", "0")
        adb("logcat", "-c")

        log("GH18-AC1 V2-AC9: a cold ACTION_SEND")
        adb("shell", "am", "force-stop", PACKAGE)
        share(f"Synthetic: cold {run_id} {base}/cold")
        # The first start of a new install on a cold emulator can be slow.
        labels = wait_for("the cold share", lambda: (l := app_labels()) and "Saved" in l and l, timeout=90)
        check(rows(labels) == [f"Synthetic: cold {run_id}\natode-e2e.example\nUnread"], "one row, for the cold share")
        check(log_count("share: cold start") == 1, "MainActivity took the share at start once")
        screenshot("mobile-cold")

        log("GH18-AC2 V2-AC10: a warm ACTION_SEND")
        share(f"Synthetic: warm {run_id} {base}/warm")
        labels = wait_for("the warm share", lambda: (l := app_labels()) and len(rows(l)) == 2 and l)
        check("Saved" in labels and "Already saved" not in labels, 'the status is "Saved"')
        check(rows(labels)[0] == f"Synthetic: warm {run_id}\natode-e2e.example\nUnread", "the warm share is the newest row")
        check(log_count("share: onNewIntent") == 1, "the share came through onNewIntent once")
        check(log_count("share: cold start") == 1, "no second cold start")
        screenshot("mobile-warm")

        log("GH18-AC2: a rotation saves nothing more")
        adb("shell", "settings", "put", "system", "user_rotation", "1")
        pause(3)
        labels = wait_for("the rotated screen", lambda: app_labels())
        check(len(rows(labels)) == 2 and "Saved" in labels and "Already saved" not in labels,
              'two rows and "Saved" after the rotation')
        screenshot("mobile-rotated")
        adb("shell", "settings", "put", "system", "user_rotation", "0")
        pause(2)

        log("GH18-AC2: a start from the recent apps repeats no share")
        adb("shell", "input", "keyevent", "KEYCODE_BACK")
        pause(2)
        share(f"Synthetic: history {run_id} {base}/history", FLAG_NEW_TASK | FLAG_LAUNCHED_FROM_HISTORY)
        labels = wait_for("the app from the recent apps", lambda: (l := app_labels()) and len(rows(l)) >= 2 and l)
        pause(2)
        labels = app_labels()
        check(len(rows(labels)) == 2, "still two rows")
        check("Saved" not in labels and "Already saved" not in labels, "no share result on the screen")
        check(log_count("share: cold start") == 1, "the old intent was not taken as a share")

        log("GH18-AC3 V2-AC8 V2-AC11: share a page from Chrome, offline")
        Page.title = f"Synthetic: Chrome share {run_id}"
        server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Page)
        port = server.server_address[1]
        threading.Thread(target=server.serve_forever, daemon=True).start()
        adb("reverse", f"tcp:{port}", f"tcp:{port}")
        page = f"http://localhost:{port}/mobile/{run_id}"
        adb("shell", "am", "start", "-a", "android.intent.action.VIEW", "-d", page, "com.android.chrome")
        wait_for("the page in Chrome", lambda: any(
            (n.get("text") or n.get("content-desc")) == "Synthetic page" for n in nodes("com.android.chrome")), 60)
        for prompt in ("No thanks", "Not now", "Got it"):
            for node in nodes("com.android.chrome"):
                if node.get("text") == prompt:
                    tap_center(node)
                    pause(1)
        adb("shell", "cmd", "connectivity", "airplane-mode", "enable")
        pause(2)
        check(adb("shell", "settings", "get", "global", "airplane_mode_on").strip() == "1",
              "the emulator is in airplane mode")
        screenshot("chrome-page-offline")
        # By id: with an update badge the label is "Update available. More
        # options", else "Customize and control Google Chrome".
        menu = wait_for("the Chrome menu button", lambda: next(
            (n for n in nodes("com.android.chrome")
             if n.get("resource-id") == "com.android.chrome:id/menu_button"), None))
        tap_center(menu)
        item = wait_for("Share in the Chrome menu", lambda: next(
            (n for n in nodes("com.android.chrome") if n.get("text") == "Share…"), None))
        tap_center(item)
        target = wait_for("Atode in the share sheet", lambda: next(
            (n for n in nodes("com.android.intentresolver") if n.get("text") == "Atode"), None))
        screenshot("chrome-share-sheet")
        tap_center(target)
        labels = wait_for("the Chrome share", lambda: (l := app_labels()) and len(rows(l)) == 3 and l)
        check("Saved" in labels, 'the status is "Saved"')
        check(rows(labels)[0] == f"Synthetic: Chrome share {run_id}\nlocalhost\nUnread", "the page is the newest row")
        check(adb("shell", "settings", "get", "global", "airplane_mode_on").strip() == "1",
              "the emulator was still in airplane mode")
        screenshot("mobile-chrome-saved")
        log(f"  saved {page} with no network")
    except (Failure, subprocess.CalledProcessError, subprocess.TimeoutExpired) as error:
        failed = str(error)
        log(f"FAILED: {failed}")
        log(f"  app labels: {app_labels()}")
        try:
            screenshot("failure")
        except (Failure, subprocess.SubprocessError):
            pass
    finally:
        if server is not None:
            server.shutdown()
        if device_ready():
            adb("shell", "cmd", "connectivity", "airplane-mode", "disable", check_exit=False)
            adb("shell", "settings", "put", "system", "user_rotation", "0", check_exit=False)
            adb("reverse", "--remove-all", check_exit=False)
        if started_emulator:
            android("emulator", "stop", AVD, check_exit=False)
        log()
        log("All checks passed." if failed is None else "Some checks failed.")
        OUTPUT.write_text("\n".join(_log_lines) + "\n", encoding="utf-8")
    return 0 if failed is None else 1


if __name__ == "__main__":
    sys.exit(main())
