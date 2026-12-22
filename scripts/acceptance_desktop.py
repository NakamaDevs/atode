"""M3-AC14 and M6-AC7: drive the real Chrome UI with agent-desktop 1.3.1 on macOS.

    AGENT_DESKTOP=/path/to/agent-desktop python scripts/acceptance_desktop.py

Without AGENT_DESKTOP, it uses agent-desktop from PATH.

It needs a build (`mise run extension:build`), agent-desktop 1.3.1, and the
macOS Accessibility and Screen Recording permissions for the terminal. It runs
e2e/acceptance/desktop_session.dart, which starts a headed Chrome with a fresh
temporary profile and the extension, then:

0. takes a screenshot of the Atode icon in the toolbar (00-toolbar-icon.png);
1. clicks the toolbar button (a physical click): the popup opens and saves
   nothing (#101). Then it presses "Save this page": the popup says "Saved."
   and storage holds the page;
2. right-clicks a link and picks "Save to Atode" from the context menu:
   storage holds the link target with an empty title;
3. clicks the toolbar button and "Save this page" again: the popup says
   "Already saved." and lists two links;
4. presses "Mark read" in the popup: storage sets readAt for that link.

At the end it checks that the evidence has 00-toolbar-icon.png and
02-context-menu.png, the icon screenshots of M6-AC7.

Snapshots, screenshots, and a step log go to build/evidence/m3-desktop/.
The script uses only the standard library.
"""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
import time
from pathlib import Path
from typing import Any, Callable

ROOT = Path(__file__).resolve().parent.parent
EVIDENCE = ROOT / "build" / "evidence" / "m3-desktop"
VERSION = "1.3.1"
TITLE = "Atode desktop article"


# M6-AC7: screenshots of the icon in the toolbar and in the context menu.
ICON_SHOTS = ("00-toolbar-icon.png", "02-context-menu.png")


def missing_shots(evidence: Path) -> list[str]:
    """The icon screenshots that are not in [evidence]."""
    return [name for name in ICON_SHOTS if not (evidence / name).is_file()]


def _walk(tree: dict[str, Any]):
    yield tree
    for child in tree.get("children", []):
        yield from _walk(child)


def find_refs(tree: dict[str, Any], role: str, name: str) -> list[str]:
    """Return the refs of nodes with [role] whose name starts with [name]."""
    return [
        node["ref_id"]
        for node in _walk(tree)
        if node.get("role") == role
        and str(node.get("name", "")).startswith(name)
        and node.get("ref_id")
    ]


def find_ref(tree: dict[str, Any], role: str, name: str) -> str | None:
    refs = find_refs(tree, role, name)
    return refs[0] if refs else None


def texts(tree: dict[str, Any]) -> list[str]:
    return [str(n.get("value") or n.get("name")) for n in _walk(tree) if n.get("role") == "statictext"]


def popup_window(windows: list[dict[str, Any]], pid: int) -> str | None:
    """The extension popup: a small window titled "Google Chrome" of [pid]."""
    for window in windows:
        if window["pid"] == pid and window["title"] == "Google Chrome" and window["bounds"]["width"] < 500:
            return window["id"]
    return None


class Run:
    def __init__(self, binary: str, log: Path, evidence: Path = EVIDENCE) -> None:
        self.binary = binary
        self.evidence = evidence
        self.log = log.open("w", encoding="utf-8")

    def note(self, text: str) -> None:
        stamp = time.strftime("%H:%M:%S")
        print(f"{stamp} {text}", flush=True)
        self.log.write(f"{stamp} {text}\n")
        self.log.flush()

    def ad(self, *args: str, save: str | None = None, ok: bool = True, secret: str | None = None) -> dict[str, Any]:
        """Run agent-desktop with [args]. [secret] never shows in an error."""
        result = subprocess.run(
            [self.binary, *args], capture_output=True, text=True, check=False, timeout=60
        )
        reply = json.loads(result.stdout)
        if save:
            (self.evidence / save).write_text(json.dumps(reply, indent=2), encoding="utf-8")
        if ok and not reply.get("ok"):
            shown = " ".join("***" if secret and arg == secret else arg for arg in args)
            raise AssertionError(f"agent-desktop {shown} failed: {reply.get('error')}")
        return reply

    def check(self, label: str, condition: bool) -> None:
        self.note(f"{'PASS' if condition else 'FAIL'} {label}")
        if not condition:
            raise AssertionError(label)


def wait_for(probe: Callable[[], Any], seconds: float = 15) -> Any:
    deadline = time.monotonic() + seconds
    while True:
        value = probe()
        if value or time.monotonic() > deadline:
            return value
        time.sleep(0.5)


def storage(state: Path) -> dict[str, Any]:
    try:
        return json.loads((state / "storage.json").read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return {}


def steps(run: Run, state: Path, article: str) -> None:
    linked = article.replace("/article", "/linked")

    def windows() -> list[dict[str, Any]]:
        return run.ad("list-windows", "--app", "Google Chrome")["data"]

    main_window = wait_for(lambda: next((w for w in windows() if w["title"] == TITLE), None))
    run.check("the test Chrome window is open", main_window is not None)
    window, pid = main_window["id"], main_window["pid"]

    def toolbar_click(shot: str) -> dict[str, Any]:
        tree = run.ad("snapshot", "--window-id", window, "-i", "--compact", save=f"{shot}-toolbar.json")
        button = find_ref(tree["data"]["tree"], "combobox", "Atode")
        run.check("the toolbar has the Atode button", button is not None)
        run.ad("click", "--headed", button)
        popup = wait_for(lambda: popup_window(windows(), pid))
        run.check("the toolbar click opens the popup", popup is not None)
        snapshot = wait_for(
            lambda: (
                s
                if "Loading…" not in texts((s := run.ad("snapshot", "--window-id", popup, "--compact"))["data"]["tree"])
                else None
            )
        )
        run.check("the popup opens with no notice", not {"Saved.", "Already saved."} & set(texts(snapshot["data"]["tree"])))
        save = find_ref(snapshot["data"]["tree"], "button", "Save this page")
        run.check("the popup has Save this page", save is not None)
        run.ad("click", save)
        snapshot = wait_for(
            lambda: (
                s
                if {"Saved.", "Already saved."}
                & set(texts((s := run.ad("snapshot", "--window-id", popup, "--compact"))["data"]["tree"]))
                else None
            )
        )
        run.check("Save this page shows a notice", bool(snapshot))
        (EVIDENCE / f"{shot}-popup.json").write_text(json.dumps(snapshot, indent=2), encoding="utf-8")
        run.ad("screenshot", "--window-id", window, str(EVIDENCE / f"{shot}.png"))
        return {"popup": popup, "tree": snapshot["data"]["tree"]}

    # M6-AC7: the Atode icon in the toolbar before the first save.
    run.ad("screenshot", "--window-id", window, str(EVIDENCE / ICON_SHOTS[0]))
    first = toolbar_click("01-save")
    run.check('the popup says "Saved."', "Saved." in texts(first["tree"]))
    saved = wait_for(lambda: article in storage(state))
    run.check("storage holds the page", bool(saved))
    run.check("the saved title is the page title", storage(state)[article]["title"] == TITLE)
    run.ad("press", "escape")

    tree = run.ad("snapshot", "--window-id", window, "-i", "--compact")["data"]["tree"]
    link = find_ref(tree, "link", "Linked page")
    run.check("the page has the link", link is not None)
    # agent-desktop 1.3.1 reports ACTION_FAILED on this right-click although
    # Chrome opens the menu, so the menu snapshot below is the real check.
    run.ad("right-click", "--headed", link, ok=False)
    menu = wait_for(
        lambda: (
            m
            if (m := run.ad("snapshot", "--window-id", window, "--surface", "menu", "--compact", ok=False)).get("ok")
            else None
        )
    )
    run.check("the right-click opens a menu", bool(menu))
    (EVIDENCE / "02-context-menu.json").write_text(json.dumps(menu, indent=2), encoding="utf-8")
    run.ad("screenshot", "--window-id", window, str(EVIDENCE / "02-context-menu.png"))
    item = find_ref(menu["data"]["tree"], "menuitem", "Save to Atode")
    run.check("the context menu has Save to Atode", item is not None)
    run.ad("click", item)
    saved = wait_for(lambda: linked in storage(state))
    run.check("storage holds the link target", bool(saved))
    run.check("the link is saved with an empty title", storage(state)[linked]["title"] == "")

    second = toolbar_click("03-two-links")
    run.check('the popup says "Already saved."', "Already saved." in texts(second["tree"]))
    marks = find_refs(second["tree"], "button", "Mark read")
    run.check("the popup lists two links", len(marks) == 2)
    run.check("the newest link is first", texts(second["tree"]).index(linked) < texts(second["tree"]).index(TITLE))

    # A physical click on a popup button did not register in a hand run, so
    # this step uses the accessibility press (AXPress).
    run.ad("click", marks[0])
    read = wait_for(lambda: storage(state).get(linked, {}).get("readAt"))
    run.check("Mark read sets readAt in storage", bool(read))
    after = run.ad("snapshot", "--window-id", second["popup"], "--compact", save="04-marked-read.json")
    run.check('the row now offers "Mark unread"', find_ref(after["data"]["tree"], "button", "Mark unread") is not None)
    run.ad("screenshot", "--window-id", window, str(EVIDENCE / "04-marked-read.png"))
    (EVIDENCE / "storage.json").write_text(json.dumps(storage(state), indent=2), encoding="utf-8")
    run.check("the evidence has the icon screenshots", not missing_shots(EVIDENCE))


def main() -> int:
    binary = os.environ.get("AGENT_DESKTOP") or shutil.which("agent-desktop")
    if not binary:
        print("Set AGENT_DESKTOP to agent-desktop 1.3.1, or put it on PATH.", file=sys.stderr)
        return 2
    version = subprocess.run([binary, "--version"], capture_output=True, text=True, check=False).stdout.split()
    if version[-1:] != [VERSION]:
        print(f"Need agent-desktop {VERSION}, found {' '.join(version)}.", file=sys.stderr)
        return 2
    shutil.rmtree(EVIDENCE, ignore_errors=True)
    EVIDENCE.mkdir(parents=True)
    state = EVIDENCE / "session"
    run = Run(binary, EVIDENCE / "acceptance.txt")
    permissions = run.ad("permissions")["data"]
    run.note(f"agent-desktop {VERSION}, permissions {json.dumps(permissions)}")
    session = subprocess.Popen(
        ["dart", "run", "acceptance/desktop_session.dart", str(state)],
        cwd=ROOT / "e2e",
        stdout=subprocess.PIPE,
        stderr=(EVIDENCE / "session.log").open("w"),
        text=True,
    )
    try:
        line = session.stdout.readline().split()
        if line[:1] != ["READY"]:
            raise AssertionError(f"The Chrome session did not start: {line}")
        run.note(f"extension {line[1]}, page {line[2]}")
        steps(run, state, line[2])
        run.note("M3-AC14 passed.")
        return 0
    except AssertionError as error:
        run.note(f"M3-AC14 failed: {error}")
        return 1
    finally:
        state.mkdir(parents=True, exist_ok=True)
        (state / "stop").touch()
        try:
            session.wait(timeout=20)
        except subprocess.TimeoutExpired:
            session.kill()


if __name__ == "__main__":
    raise SystemExit(main())
