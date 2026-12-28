"""Android share E2E: each shared link is saved one time (#169).

Usage: python scripts/mobile_share_e2e.py [--apk FILE] [--label NAME]
           [--runs N] [--timing-only]

It creates a new emulator for the run, starts it headless, and deletes it at
the end. It never uses an emulator that already runs. The script sends each
share with adb. Maestro checks what the person sees. The checks are:

1. A share to the closed app, and one to the open app.
2. Two shares, one directly after the other, to the closed and the open app.
3. After a stop and a new start, each link is there one time and no old
   message shows.
4. After Android ends the process and the person opens the app from the
   recent apps more than one minute later, no old message shows.
5. The timing case: Android makes the activity again 0.1, 0.2 and 0.3 s
   after a share to the closed app. The script changes the font weight,
   which is not in android:configChanges. Each run ends as "saved",
   "no message", "lost" or "not known". A run with no re-creation proves
   nothing, so it does not count and the script does it again.

Without --apk, it builds the release APK (mise run mobile:package). To see the fault, give it the APK of an
older commit with --apk and --timing-only: the exit code is 1.

All data is synthetic: links on atode-e2e.example. Output:
build/evidence/mobile-share-<label>-output.txt and the screenshots in
build/evidence/mobile-share-<label>/.
"""

from __future__ import annotations

import argparse
import collections
import datetime
import hashlib
import os
import re
import secrets
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from pathlib import Path

import mobile_sync_e2e as base
from mobile_sync_e2e import PACKAGE, Failure, check, log, run, wait_for

ACTIVITY = f"{PACKAGE}/.MainActivity"
IMAGE = "system-images;android-35;google_apis_playstore;arm64-v8a"
AVD_NAME = "atode-share-e2e"
DELAYS = (0.1, 0.2, 0.3)
MIN_RUNS = 6
# How many times one run starts again when the change made no re-creation.
TRIES = 3
# MobileController.statusAge is one minute.
OLD_MESSAGE_SECONDS = 70
FLAG_NEW_TASK = "0x10000000"

SAVED, NO_MESSAGE, LOST, NOT_KNOWN = "saved", "no message", "lost", "not known"


def send(title: str, url: str) -> str:
    """The device command that shares [title] and [url] to the app."""
    text = f"{title} {url}"
    if not re.fullmatch(r"[A-Za-z0-9 ./:-]+", text):
        raise ValueError("the text of a share must be plain, synthetic text")
    return (f"am start -a android.intent.action.SEND -t text/plain -f {FLAG_NEW_TASK} "
            f"--es android.intent.extra.TEXT '{text}' -n {ACTIVITY} >/dev/null")


def remake(delay: float, weight: int) -> str:
    """The device command that makes the activity again after [delay]."""
    return f"sleep {delay}; settings put secure font_weight_adjustment {weight}"


def created(events: str) -> int:
    """How many times Android created the activity in an event log."""
    return len(re.findall(rf"wm_on_create_called: .*{re.escape(PACKAGE)}\.MainActivity", events))


def outcome(row: bool, message: bool, lost: bool) -> str:
    """The result of one timing run from the three Maestro checks."""
    if row:
        return SAVED if message else NO_MESSAGE
    return LOST if lost else NOT_KNOWN


def plan(runs: int) -> list[float]:
    """The delay of each run: each delay the same number of times."""
    return [DELAYS[n % len(DELAYS)] for n in range(runs)]


def free_port(devices: str) -> int:
    """An emulator port that no device in `adb devices` uses."""
    for port in range(5600, 5680, 2):
        if f"emulator-{port}" not in devices:
            return port
    raise Failure("no free emulator port")


class Emulator(base.AndroidDevice):
    """A new emulator that only this run uses."""

    def __init__(self) -> None:
        super().__init__()
        self.sdk = Path(os.environ.get("ANDROID_HOME") or Path.home() / "Library/Android/sdk")
        self.home = Path(tempfile.mkdtemp(prefix="atode-share-avd-"))
        self.process: subprocess.Popen | None = None

    def adb(self, *args: str, check_exit: bool = True) -> str:
        return run(self.adb_path, "-s", self.maestro_id, *args, check_exit=check_exit, timeout=300)

    def shell(self, command: str, check_exit: bool = True) -> str:
        return self.adb("shell", command, check_exit=check_exit)

    def start(self) -> None:
        if not (self.sdk / IMAGE.replace(";", "/")).is_dir():
            raise Failure(f"the system image is not installed: {IMAGE}")
        env = {**os.environ, "ANDROID_AVD_HOME": str(self.home)}
        run(str(self.sdk / "cmdline-tools/latest/bin/avdmanager"), "create", "avd", "--name", AVD_NAME,
            "--package", IMAGE, "--device", "pixel_7", env=env)
        port = free_port(run(self.adb_path, "devices"))
        self.maestro_id = f"emulator-{port}"
        log(f"Starting a new emulator, {self.maestro_id}, headless ...")
        self.process = subprocess.Popen(
            [str(self.sdk / "emulator/emulator"), "-avd", AVD_NAME, "-port", str(port), "-no-window",
             "-no-audio", "-no-boot-anim", "-no-snapshot", "-memory", "4096"],
            env=env, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

        def booted() -> bool:
            if self.process.poll() is not None:
                raise Failure(f"the emulator stopped with code {self.process.returncode}")
            return self.adb("shell", "getprop", "sys.boot_completed", check_exit=False).strip() == "1"

        wait_for("the emulator", booted, timeout=300)
        self.name = f"new {AVD_NAME}, Android {self.shell('getprop ro.build.version.release').strip()}"

    def stop(self) -> None:
        if self.process and self.process.poll() is None:
            self.adb("emu", "kill", check_exit=False)
            try:
                self.process.wait(timeout=60)
            except subprocess.TimeoutExpired:
                self.process.kill()
                self.process.wait(timeout=30)
        shutil.rmtree(self.home, ignore_errors=True)


class Checks:
    def __init__(self, device: Emulator, shots: Path) -> None:
        self.device = device
        self.shots = shots
        self.id = secrets.token_hex(3)
        self.weight = 0
        self.debug = Path(tempfile.mkdtemp(prefix="atode-maestro-"))

    def sees(self, flow: str, **env: str) -> bool:
        """Whether the Maestro [flow] passes."""
        args = ["mise", "exec", "--", "maestro", "--device", self.device.maestro_id, "test",
                "--debug-output", str(self.debug)]
        for key, value in env.items():
            args += ["-e", f"{key}={value}"]
        done = subprocess.run([*args, str(base.FLOWS / flow)], cwd=base.APP, env=base.mise_env(),
                              capture_output=True, text=True, timeout=300)
        return done.returncode == 0

    def screenshot(self, name: str) -> None:
        path = self.shots / f"{name}.png"
        with path.open("wb") as out:
            subprocess.run([self.device.adb_path, "-s", self.device.maestro_id, "exec-out", "screencap", "-p"],
                           stdout=out, check=True)
        log(f"  screenshot: {path.relative_to(base.ROOT)}")

    def link(self, name: str) -> tuple[str, str]:
        slug = name.replace(" ", "-")
        return f"Synthetic {self.id} {name}", f"https://atode-e2e.example/share/{self.id}/{slug}"

    def close(self) -> None:
        self.device.shell(f"am force-stop {PACKAGE}")
        time.sleep(1)

    def open(self) -> None:
        self.device.shell(f"am start -a android.intent.action.MAIN -c android.intent.category.LAUNCHER "
                          f"-n {ACTIVITY} >/dev/null")
        time.sleep(5)

    def saved(self, *names: str) -> None:
        for name in names:
            check(self.sees("share_row.yaml", TITLE=self.link(name)[0]), f'"{name}" is in one row')
        check(self.sees("share_message.yaml"), 'the app shows "Saved"')

    def listed(self, names: list[str]) -> None:
        """Each link, from the newest to the oldest, is there one time."""
        for name in reversed(names):
            check(self.sees("share_listed.yaml", TITLE=self.link(name)[0]), f'"{name}" is in one row after the new start')

    def normal(self) -> None:
        names = []

        def share(*new: str) -> None:
            names.extend(new)
            # One device shell for all, so that adb adds no time between them.
            self.device.shell("; ".join(send(*self.link(name)) for name in new))
            self.saved(*new)

        log("GH18-AC1: a share to the closed app")
        self.close()
        share("cold")
        self.screenshot("1-cold")
        log("GH18-AC2: a share to the open app")
        share("warm")
        log("GH169-AC4: two shares, one directly after the other, to the closed app")
        self.close()
        share("closed first", "closed second")
        self.screenshot("2-two-shares")
        log("GH169-AC4: two shares, one directly after the other, to the open app")
        share("open first", "open second")

        log("GH169-AC3: Android ends the process, and the app opens later from the recent apps")
        self.device.shell("input keyevent KEYCODE_HOME")
        time.sleep(5)
        self.device.shell(f"am kill {PACKAGE}")
        time.sleep(2)
        check(not self.device.shell(f"pidof {PACKAGE}", check_exit=False).strip(), "the process ended")
        time.sleep(OLD_MESSAGE_SECONDS)
        self.device.shell("input keyevent KEYCODE_APP_SWITCH")
        time.sleep(3)
        width, height = map(int, re.findall(r"(\d+)x(\d+)", self.device.shell("wm size"))[-1])
        self.device.shell(f"input tap {width // 2} {height // 2}")
        time.sleep(5)
        check(self.sees("share_no_message.yaml"), "the app shows no old message")
        self.screenshot("3-recent-apps")

        log("GH169-AC2, GH169-AC5: a stop and a new start")
        self.close()
        self.open()
        check(self.sees("share_no_message.yaml"), "the app shows no old message")
        self.screenshot("4-new-start")
        self.listed(names)

    def timing_run(self, number: int, delay: float) -> tuple[str, str] | None:
        """The name and the result of one run, or None with no re-creation."""
        name = f"timing {number}"
        self.close()
        self.weight = 300 - self.weight
        self.device.adb("logcat", "-b", "all", "-c")
        self.device.shell(f"{send(*self.link(name))}; {remake(delay, self.weight)}")
        time.sleep(8)
        made = created(self.device.adb("logcat", "-d", "-b", "events"))
        if made < 2:
            log(f"  run {number}: {delay} s, no re-creation: it does not count")
            return None
        title = self.link(name)[0]
        row = self.sees("share_row.yaml", TITLE=title)
        message = row and self.sees("share_message.yaml")
        self.screenshot(f"timing-{number}")
        lost = False
        if not row:
            self.close()
            self.open()
            lost = self.sees("share_lost.yaml", TITLE=title)
        result = outcome(row, message, lost)
        log(f"  run {number}: {delay} s, activity created {made} times: {result}")
        return name, result

    def timing(self, runs: int) -> collections.Counter:
        log("GH169-AC1, GH169-AC3: Android makes the activity again after a share")
        self.device.shell(f"pm clear {PACKAGE}")
        self.open()
        self.close()
        results: collections.Counter = collections.Counter()
        names = []
        number = 0
        for delay in plan(runs):
            for _ in range(TRIES):
                number += 1
                done = self.timing_run(number, delay)
                if done:
                    name, result = done
                    results[result] += 1
                    if result in (SAVED, NO_MESSAGE):
                        names.append(name)
                    break
            else:
                raise Failure(f"no re-creation {delay} s after the share in {TRIES} tries")
        log("GH169-AC2: a stop and a new start after the timing runs")
        self.close()
        self.open()
        check(self.sees("share_no_message.yaml"), "the app shows no old message")
        self.screenshot("5-after-timing")
        self.listed(names)
        return results


def arguments(args: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="The Android share E2E (#169).")
    parser.add_argument("--apk", type=Path)
    parser.add_argument("--label", default="current")
    parser.add_argument("--runs", type=int, default=MIN_RUNS)
    parser.add_argument("--timing-only", action="store_true")
    options = parser.parse_args(args)
    if options.runs < MIN_RUNS:
        parser.error(f"--runs must be {MIN_RUNS} or more")
    if not re.fullmatch(r"[a-z0-9-]+", options.label):
        parser.error("--label takes only a-z, 0-9 and -")
    if options.apk is not None and not options.apk.is_file():
        parser.error(f"no APK at {options.apk}")
    return options


def build() -> Path:
    log("Building the release APK (mise run mobile:package) ...")
    run("mise", "run", "mobile:package", cwd=base.ROOT)
    version = (base.APP / "pubspec.yaml").read_text().split("\nversion: ")[1].split()[0]
    return base.ROOT / "build" / "mobile" / f"atode-mobile-{version}.apk"


def main() -> int:
    options = arguments(sys.argv[1:])
    # A stop of the script must also stop its emulator.
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(143))
    shots = base.EVIDENCE / f"mobile-share-{options.label}"
    shutil.rmtree(shots, ignore_errors=True)
    shots.mkdir(parents=True)
    device = Emulator()
    checks = Checks(device, shots)
    passed = False
    try:
        apk = options.apk or build()
        device.start()
        log("Atode Android share E2E (#169)")
        log(f"date:     {datetime.datetime.now(datetime.UTC).strftime('%Y-%m-%dT%H:%M:%SZ')}")
        # With --apk, the label says which code the APK has.
        log(f"checks:   commit {run('git', '-C', str(base.ROOT), 'rev-parse', 'HEAD').strip()}")
        log(f"label:    {options.label}")
        log(f"apk:      {apk.name}, sha256 {hashlib.sha256(apk.read_bytes()).hexdigest()}")
        log(f"emulator: {device.name}")
        log()
        device.adb("install", str(apk))
        checks.open()
        check(checks.sees("share_no_message.yaml"), "a new install starts, and Maestro sees the app")
        if not options.timing_only:
            checks.normal()
        results = checks.timing(options.runs)
        log(f"Timing result, {options.runs} runs: "
            + ", ".join(f"{name} {results[name]}" for name in (SAVED, NO_MESSAGE, LOST, NOT_KNOWN)))
        passed = results[SAVED] == options.runs
        log("PASS: all share checks passed." if passed else "FAILED: not each timing run ended as saved.")
    except Exception as error:  # noqa: BLE001 - every failure ends the run
        log(f"FAILED: {error}")
        try:
            checks.screenshot("failure")
        except Exception:  # noqa: BLE001
            pass
    finally:
        device.stop()
        shutil.rmtree(checks.debug, ignore_errors=True)
        output = base.EVIDENCE / f"mobile-share-{options.label}-output.txt"
        output.write_text("\n".join(base._log_lines) + "\n")
    return 0 if passed else 1


if __name__ == "__main__":
    sys.exit(main())
