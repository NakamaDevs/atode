"""Mobile sync E2E against a local Atode server (#20, GH20-AC7).

Usage: python scripts/mobile_sync_e2e.py android|ios

Builds the app, installs it on the Android emulator or the iOS simulator
(headless), and starts a local Serverpod server with a new database and a
random token (e2e/bin/mobile_sync_server.dart). Then it checks:

1. GH20-AC3: a wrong token shows "The server refused the token.".
2. GH20-AC1, GH20-AC3: the run token shows "Connected.", and the screen
   shows "Connected to <host> with a saved token." and no token.
3. GH20-AC4, GH20-AC7: a link shared to the app reaches the server.
4. GH20-AC4, GH20-AC7: a link that another client saves shows in the app
   after a pull to refresh, with "Synced at".
5. V2-AC15: no app log (Android) and no app file (iOS) holds the token.
6. GH69-AC17: the archive screen deletes 1 archived link, then 2 more with
   Select all, and the server keeps 3 tombstones.
7. GH20-AC6: Disconnect removes the token.

The token goes to Maestro only in the environment variable
MAESTRO_ATODE_TOKEN. This script never prints it: every logged text has the
token replaced with <token>. All data is synthetic: links on
atode-e2e.example. Output: build/evidence/mobile-sync-<platform>-output.txt
and the screenshots in build/evidence/mobile-sync/.
"""

from __future__ import annotations

import datetime
import json
import os
import secrets
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
APP = ROOT / "apps" / "mobile"
FLOWS = APP / "maestro"
PACKAGE = "com.nakamadevs.atode"
OLD_PACKAGE = "dev.nakamadevs.atode"
GROUP = "group.com.nakamadevs.atode"
AVD = os.environ.get("ATODE_MOBILE_AVD", "Pixel_9_API_35")
IOS_DEVICE = os.environ.get("ATODE_IOS_DEVICE", "iPhone 18 Pro")
IOS_RUNTIME = os.environ.get("ATODE_IOS_RUNTIME", "iOS 27.2")
# Optional: a deployed server that gets one wrong, synthetic token. It
# proves the https path with no real token to create or revoke.
DEPLOYED_URL = os.environ.get("ATODE_SYNC_DEPLOYED_URL", "")
EVIDENCE = ROOT / "build" / "evidence"
SHOTS = EVIDENCE / "mobile-sync"

_log_lines: list[str] = []
_secrets: list[str] = []


class Failure(Exception):
    pass


def redact(text: str) -> str:
    for secret in _secrets:
        text = text.replace(secret, "<token>")
    return text


def log(line: str = "") -> None:
    line = redact(line)
    print(line, flush=True)
    _log_lines.append(line)


def check(ok: bool, what: str) -> None:
    if not ok:
        raise Failure(what)
    log(f"  ok: {what}")


def run(*args: str, cwd: Path | None = None, env: dict[str, str] | None = None,
        check_exit: bool = True, timeout: float = 900) -> str:
    done = subprocess.run(args, cwd=cwd, env=env, capture_output=True, text=True, timeout=timeout)
    if check_exit and done.returncode != 0:
        tail = (done.stdout + done.stderr).strip()[-2000:]
        raise Failure(redact(f"{' '.join(args[:5])} ... exited {done.returncode}:\n{tail}"))
    return done.stdout


def wait_for(what: str, test, timeout: float = 60):
    end = time.monotonic() + timeout
    while True:
        value = test()
        if value:
            return value
        if time.monotonic() > end:
            raise Failure(f"timed out waiting for {what}")
        time.sleep(1)


def mise_env(**extra: str) -> dict[str, str]:
    env = dict(os.environ)
    env.update(
        MISE_EXEC_AUTO_INSTALL="false",
        FLUTTER_SUPPRESS_ANALYTICS="true",
        MAESTRO_CLI_NO_ANALYTICS="1",
        MAESTRO_CLI_ANALYSIS_NOTIFICATION_DISABLED="true",
        MAESTRO_DISABLE_UPDATE_CHECK="true",
    )
    env.update(extra)
    return env


class Device:
    """The emulator or the simulator."""

    name = ""
    maestro_id = ""
    started = False

    def start(self) -> None: ...
    def install(self) -> None: ...
    def reach(self, port: int) -> None: ...
    def share(self, url: str, title: str) -> None: ...
    def screenshot(self, name: str) -> None: ...
    def leaks(self, token: str) -> list[str]: ...
    def stop(self) -> None: ...


class AndroidDevice(Device):
    def __init__(self) -> None:
        sdk = os.environ.get("ANDROID_HOME") or str(Path.home() / "Library/Android/sdk")
        adb = Path(sdk) / "platform-tools" / "adb"
        self.adb_path = str(adb) if adb.exists() else (shutil.which("adb") or "adb")

    def adb(self, *args: str, check_exit: bool = True) -> str:
        return run(self.adb_path, *args, check_exit=check_exit, timeout=300)

    def start(self) -> None:
        if "\tdevice" not in self.adb("devices", check_exit=False):
            log(f"Starting the emulator {AVD} headless ...")
            # Agents always pass --no-metrics to Android CLI (V2 spec, Q4).
            run("android", "--no-metrics", "emulator", "start", "--headless", AVD)
            self.started = True
        wait_for("the emulator", lambda: self.adb("shell", "getprop", "sys.boot_completed",
                                                  check_exit=False).strip() == "1", timeout=300)
        serial = [line.split("\t")[0] for line in self.adb("devices").splitlines() if "\tdevice" in line]
        self.maestro_id = serial[0]
        release = self.adb("shell", "getprop", "ro.build.version.release").strip()
        self.name = f"{AVD}, Android {release}"

    def install(self) -> None:
        run("mise", "run", "mobile:package", cwd=ROOT)
        version = (APP / "pubspec.yaml").read_text().split("\nversion: ")[1].split()[0]
        apk = ROOT / "build" / "mobile" / f"atode-mobile-{version}.apk"
        self.adb("uninstall", PACKAGE, check_exit=False)
        self.adb("uninstall", OLD_PACKAGE, check_exit=False)
        self.adb("install", "-r", str(apk))
        self.adb("shell", "cmd", "connectivity", "airplane-mode", "disable")
        self.adb("logcat", "-c")
        self.adb("shell", "am", "start", "-n", f"{PACKAGE}/.MainActivity")
        log(f"app: {apk.name} (release APK)")

    def reach(self, port: int) -> None:
        self.adb("reverse", f"tcp:{port}", f"tcp:{port}")

    def share(self, url: str, title: str) -> None:
        self.adb("shell", "am", "start", "-a", "android.intent.action.SEND", "-t", "text/plain",
                 "--es", "android.intent.extra.TEXT", f"'{title} {url}'", "-n", f"{PACKAGE}/.MainActivity")

    def screenshot(self, name: str) -> None:
        path = SHOTS / f"android-{name}.png"
        with path.open("wb") as out:
            subprocess.run([self.adb_path, "exec-out", "screencap", "-p"], stdout=out, check=True)
        log(f"  screenshot: build/evidence/mobile-sync/{path.name}")

    def leaks(self, token: str) -> list[str]:
        logcat = self.adb("logcat", "-d")
        return ["logcat"] if token in logcat else []

    def stop(self) -> None:
        self.adb("reverse", "--remove-all", check_exit=False)
        if self.started:
            self.adb("emu", "kill", check_exit=False)


class IosDevice(Device):
    def simctl(self, *args: str, check_exit: bool = True) -> str:
        return run("xcrun", "simctl", *args, check_exit=check_exit, timeout=300)

    def start(self) -> None:
        data = json.loads(self.simctl("list", "devices", "available", "--json"))
        for runtime, devices in data["devices"].items():
            name = runtime.rsplit(".", 1)[-1].replace("iOS-", "iOS ").replace("-", ".")
            for device in devices:
                if name == IOS_RUNTIME and device["name"] == IOS_DEVICE:
                    self.maestro_id = device["udid"]
                    if device["state"] != "Booted":
                        log(f"Booting {IOS_DEVICE} ({IOS_RUNTIME}) headless ...")
                        self.simctl("boot", self.maestro_id)
                        self.started = True
        if not self.maestro_id:
            raise Failure(f"no available {IOS_DEVICE} simulator with {IOS_RUNTIME}")
        self.simctl("bootstatus", self.maestro_id, "-b")
        self.name = f"{IOS_DEVICE}, {IOS_RUNTIME}"

    def install(self) -> None:
        run("mise", "run", "mobile:package:ios", cwd=ROOT)
        version = (APP / "pubspec.yaml").read_text().split("\nversion: ")[1].split()[0]
        archive = ROOT / "build" / "mobile" / f"atode-mobile-{version}-ios-simulator.zip"
        unpacked = Path(tempfile.mkdtemp(prefix="atode-sync-ios-"))
        run("ditto", "-x", "-k", str(archive), str(unpacked))
        for bundle in (OLD_PACKAGE, PACKAGE):
            self.simctl("uninstall", self.maestro_id, bundle, check_exit=False)
        self.simctl("install", self.maestro_id, str(unpacked / "Atode.app"))
        shutil.rmtree(unpacked)
        self.simctl("launch", self.maestro_id, PACKAGE)
        log(f"app: {archive.name}")

    def reach(self, port: int) -> None:
        pass  # The simulator shares the loopback address of the Mac.

    def share(self, url: str, title: str) -> None:
        # The Safari share was proven in #19 (GH19-AC2). This run writes the
        # inbox file that the extension writes, with the app in the
        # background, and the app reads it on resume.
        self.simctl("launch", self.maestro_id, "com.apple.Preferences")
        time.sleep(2)
        group = Path(self.simctl("get_app_container", self.maestro_id, PACKAGE, GROUP).strip())
        inbox = group / "inbox"
        inbox.mkdir(parents=True, exist_ok=True)
        record = {"v": 1, "url": url, "text": None, "subject": title,
                  "at": datetime.datetime.now(datetime.UTC).strftime("%Y-%m-%dT%H:%M:%SZ")}
        (inbox / f"{secrets.token_hex(8).upper()}.json").write_text(json.dumps(record))
        self.simctl("launch", self.maestro_id, PACKAGE)

    def screenshot(self, name: str) -> None:
        path = SHOTS / f"ios-{name}.png"
        self.simctl("io", self.maestro_id, "screenshot", str(path))
        log(f"  screenshot: build/evidence/mobile-sync/{path.name}")

    def leaks(self, token: str) -> list[str]:
        found = []
        data = Path(self.simctl("get_app_container", self.maestro_id, PACKAGE, "data").strip())
        group = Path(self.simctl("get_app_container", self.maestro_id, PACKAGE, GROUP).strip())
        for folder in (data, group):
            for path in folder.rglob("*"):
                if path.is_file() and token.encode() in path.read_bytes():
                    found.append(str(path.relative_to(folder)))
        # The unified log of the app process for this run.
        device_log = self.simctl("spawn", self.maestro_id, "log", "show", "--last", "20m",
                                 "--predicate", 'process == "Runner"', "--style", "compact")
        if token in device_log:
            found.append("device log")
        return found

    def stop(self) -> None:
        if self.started:
            self.simctl("shutdown", self.maestro_id, check_exit=False)


class Server:
    """The local server of e2e/bin/mobile_sync_server.dart."""

    def __init__(self, token_file: Path) -> None:
        self.process = subprocess.Popen(
            ["dart", "run", "e2e/bin/mobile_sync_server.dart", str(token_file)],
            cwd=ROOT, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
        line = self.process.stdout.readline()
        if not line.startswith("{"):
            raise Failure("the local server did not start")
        info = json.loads(line)
        self.url, self.port = info["url"], info["port"]
        self.token = token_file.read_text()
        token_file.unlink()

    def ask(self, command: str) -> str:
        self.process.stdin.write(command + "\n")
        self.process.stdin.flush()
        return self.process.stdout.readline().strip()

    def stop(self) -> None:
        if self.process.poll() is None:
            self.process.stdin.close()
            try:
                self.process.wait(timeout=120)
            except subprocess.TimeoutExpired:
                # SIGTERM also stops the server and drops the database.
                self.process.terminate()
                self.process.wait(timeout=120)


def main() -> int:
    if len(sys.argv) != 2 or sys.argv[1] not in ("android", "ios"):
        print(__doc__.split("\n\n")[1], file=sys.stderr)
        return 64
    platform = sys.argv[1]
    output = EVIDENCE / f"mobile-sync-{platform}-output.txt"
    run_id = secrets.token_hex(4)
    base = f"https://atode-e2e.example/mobile-sync/{run_id}"
    SHOTS.mkdir(parents=True, exist_ok=True)
    for old in SHOTS.glob(f"{platform}-*.png"):
        old.unlink()

    device: Device = AndroidDevice() if platform == "android" else IosDevice()
    server: Server | None = None
    debug = Path(tempfile.mkdtemp(prefix="atode-maestro-"))
    failed: str | None = None

    def maestro(flow: str, token: str = "", **env: str) -> None:
        args = ["mise", "exec", "--", "maestro", "--device", device.maestro_id, "test",
                "--debug-output", str(debug)]
        for key, value in env.items():
            args += ["-e", f"{key}={value}"]
        run(*args, str(FLOWS / flow), cwd=APP,
            env=mise_env(MAESTRO_ATODE_TOKEN=token), timeout=300)

    try:
        token_file = Path(tempfile.mkdtemp(prefix="atode-sync-")) / "token"
        log("Starting the local server ...")
        server = Server(token_file)
        _secrets.append(server.token)
        token_file.parent.rmdir()
        device.start()
        commit = run("git", "-C", str(ROOT), "rev-parse", "HEAD").strip()
        dirty = run("git", "-C", str(ROOT), "status", "--porcelain").strip()
        log(f"Atode mobile sync E2E on {platform} (GH20-AC7)")
        log(f"date:    {datetime.datetime.now(datetime.UTC).strftime('%Y-%m-%dT%H:%M:%SZ')}")
        log(f"commit:  {commit}{' (with local changes)' if dirty else ''}")
        log(f"device:  {device.name}")
        log(f"server:  {server.url} (local, new database, random token of {len(server.token)} characters)")
        log(f"run:     {run_id}")
        device.install()
        device.reach(server.port)
        log()

        log("GH20-AC3: a wrong token")
        wrong = secrets.token_hex(24)
        _secrets.append(wrong)
        maestro("sync_connect.yaml", token=wrong, SERVER_URL=server.url,
                EXPECT="The server refused the token\\.")
        check(True, 'the app shows "The server refused the token."')
        device.screenshot("1-refused")
        maestro("sync_back.yaml")
        log()

        log("GH20-AC1 GH20-AC3: the run token")
        maestro("sync_connect.yaml", token=server.token, SERVER_URL=server.url, EXPECT="Connected\\.")
        check(True, 'the app shows "Connected." and "Connected to <host> with a saved token."')
        hierarchy = run("mise", "exec", "--", "maestro", "--device", device.maestro_id, "hierarchy",
                        cwd=APP, env=mise_env(), timeout=120)
        check(server.token not in hierarchy, "no text on the screen holds the token")
        device.screenshot("2-connected")
        maestro("sync_back.yaml")
        log()

        log("GH20-AC4 GH20-AC7: a shared link reaches the server")
        shared = f"{base}/shared"
        device.share(shared, f"Synthetic shared {run_id}")
        wait_for("the shared link on the server", lambda: server.ask(f"has {shared}") == "yes", timeout=60)
        check(True, "the server has the shared link")
        log()

        log("GH20-AC4 GH20-AC7: a link from another client shows after a pull")
        remote = f"{base}/remote"
        title = f"Synthetic remote {run_id}"
        check(server.ask(f"save {remote} {title}") == "ok", "another client saved a link")
        maestro("sync_pull.yaml", TITLE=title)
        check(True, 'the list shows the link and "Synced at"')
        device.screenshot("3-synced")
        log()

        log("GH69-AC17: the archive screen deletes archived links")
        archived_base = f"{base}/archived"
        archived_title = f"Synthetic archived {run_id}"
        check(server.ask(f"archived {archived_base} 3 {archived_title}") == "ok",
              "another client saved 3 archived links")
        marker = f"Synthetic marker {run_id}"
        check(server.ask(f"save {base}/marker {marker}") == "ok", "another client saved a live marker link")
        maestro("archive_delete.yaml", MARKER=marker, TITLE=archived_title)
        check(True, 'the app deleted 1 link, then 2 with "Select all", and shows "No archived links."')
        device.screenshot("3b-archive-empty")
        wait_for("3 tombstones on the server",
                 lambda: server.ask(f"tombstones {archived_base}") == "3", timeout=60)
        check(True, "the server has 3 tombstones of the run")
        maestro("sync_back.yaml")
        log()

        log("V2-AC15: the token is in no app log or file")
        leaks = device.leaks(server.token)
        where = "the app log (logcat)" if platform == "android" else "the app containers and the app log"
        check(not leaks, f"no file or log line in {where} holds the run token {leaks or ''}".strip())
        log()

        log("GH20-AC6: Disconnect")
        maestro("sync_disconnect.yaml")
        check(True, 'the app shows "Sync is off."')
        device.screenshot("4-disconnected")
        maestro("sync_back.yaml")

        if DEPLOYED_URL:
            log()
            log(f"GH20-AC3 on {DEPLOYED_URL}: a wrong, synthetic token over https")
            probe = secrets.token_hex(24)
            _secrets.append(probe)
            maestro("sync_connect.yaml", token=probe, SERVER_URL=DEPLOYED_URL,
                    EXPECT="The server refused the token\\.")
            check(True, 'the deployed server refused the token, and the app shows "The server refused the token."')
            device.screenshot("5-deployed-refused")
            maestro("sync_back.yaml")
            maestro("sync_disconnect.yaml")
            check(True, "Disconnect removed the synthetic token")
    except Exception as error:  # noqa: BLE001 - every failure ends the run
        failed = redact(str(error))
        log(f"FAIL: {failed}")
        try:
            device.screenshot("failure")
        except Exception:  # noqa: BLE001
            pass
    finally:
        maestro_logs = [str(p.relative_to(debug)) for p in debug.rglob("*")
                        if p.is_file() and any(s.encode() in p.read_bytes() for s in _secrets[:1])]
        shutil.rmtree(debug, ignore_errors=True)
        log()
        log(f"Maestro debug files with the run token: {len(maestro_logs)} (deleted with the folder)")
        if server:
            server.stop()
            log("The local server stopped and its database was dropped.")
        device.stop()
    log("PASS: all sync checks passed." if failed is None else "FAILED")
    EVIDENCE.mkdir(parents=True, exist_ok=True)
    output.write_text("\n".join(_log_lines) + "\n")
    return 0 if failed is None else 1


if __name__ == "__main__":
    sys.exit(main())
