"""M5-AC10: the options page and sync in the real Chrome UI, with agent-desktop 1.3.1.

    AGENT_DESKTOP=/path/to/agent-desktop python scripts/acceptance_desktop_sync.py

It needs what scripts/acceptance_desktop.py needs, plus Docker for the local
Postgres (`mise run acceptance:desktop:sync` starts it). It runs
e2e/acceptance/desktop_session.dart with --server, which starts the real Atode
server on a fresh database and a headed Chrome with a fresh profile, then:

1. right-clicks the toolbar button and picks "Options": the options page opens;
2. types the server URL and the token, and presses Save: the page says
   "Connected.";
3. goes back to the article tab and clicks the toolbar button (a physical
   click), then presses "Save this page": the popup says "Saved.", and the server's list holds the page.

Snapshots, screenshots, and a step log go to build/evidence/m5-desktop/. The
session dir, which holds the random token, is a temporary dir outside the
evidence, and the script deletes it at the end.
"""

from __future__ import annotations

import json
import os
import shutil
import signal
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any

from acceptance_desktop import ROOT, TITLE, VERSION, Run, _walk, find_ref, popup_window, texts, wait_for

EVIDENCE = ROOT / "build" / "evidence" / "m5-desktop"
FIELD_ROLES = {"textfield", "securetextfield", "searchfield"}


def find_field(tree: dict[str, Any], label: str) -> str | None:
    """The ref of the text or password field whose name starts with [label]."""
    for node in _walk(tree):
        if node.get("role") in FIELD_ROLES and str(node.get("name", "")).startswith(label) and node.get("ref_id"):
            return node["ref_id"]
    return None


def read_state(state: Path, name: str, default: Any) -> Any:
    """The JSON in [state]/[name], or [default] when it is missing or broken."""
    try:
        return json.loads((state / name).read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return default


def steps(run: Run, state: Path, article: str) -> None:
    server = read_state(state, "server.json", {})
    run.check("the session started the Atode server", bool(server.get("url")))

    def windows() -> list[dict[str, Any]]:
        return run.ad("list-windows", "--app", "Google Chrome")["data"]

    main_window = wait_for(lambda: next((w for w in windows() if w["title"] == TITLE), None))
    run.check("the test Chrome window is open", main_window is not None)
    window, pid = main_window["id"], main_window["pid"]

    def snapshot(
        save: str | None = None, surface: str | None = None, ok: bool = True, interactive: bool = True
    ) -> dict[str, Any]:
        # An interactive (-i) snapshot leaves out static text, so text
        # checks pass interactive=False.
        extra = (["--surface", surface] if surface else []) + (["-i"] if interactive else [])
        return run.ad("snapshot", "--window-id", window, "--compact", *extra, save=save, ok=ok)

    button = find_ref(snapshot("01-toolbar.json")["data"]["tree"], "combobox", "Atode")
    run.check("the toolbar has the Atode button", button is not None)
    # As in M3-AC14, agent-desktop 1.3.1 reports ACTION_FAILED on this
    # right-click although Chrome opens the menu; the menu snapshot checks it.
    run.ad("right-click", "--headed", button, ok=False)
    menu = wait_for(lambda: m if (m := snapshot(surface="menu", ok=False)).get("ok") else None)
    run.check("the right-click opens the toolbar menu", bool(menu))
    (run.evidence / "02-toolbar-menu.json").write_text(json.dumps(menu, indent=2), encoding="utf-8")
    run.ad("screenshot", "--window-id", window, str(run.evidence / "02-toolbar-menu.png"))
    options = find_ref(menu["data"]["tree"], "menuitem", "Options")
    run.check("the toolbar menu has Options", options is not None)
    run.ad("click", options)

    page = wait_for(lambda: next((w for w in windows() if w["pid"] == pid and w["title"].startswith("Atode settings")), None))
    run.check("Options opens the options page", page is not None)
    tree = wait_for(lambda: t if find_field(t := snapshot()["data"]["tree"], "Server URL") else None)
    run.check("the options page has the Server URL field", bool(tree))
    url_field, token_field = find_field(tree, "Server URL"), find_field(tree, "API token")
    run.check("the options page has the API token field", token_field is not None)
    run.ad("type", "--headed", url_field, server["url"])
    run.ad("type", "--headed", token_field, server["token"], secret=server["token"])
    save = find_ref(tree, "button", "Save")
    run.check("the options page has Save", save is not None)
    run.ad("click", save)
    connected = wait_for(
        lambda: t if "Connected." in texts((t := snapshot(interactive=False))["data"]["tree"]) else None
    )
    run.check('the options page says "Connected."', bool(connected))
    (run.evidence / "03-connected.json").write_text(json.dumps(connected, indent=2), encoding="utf-8")
    run.ad("screenshot", "--window-id", window, str(run.evidence / "03-connected.png"))
    run.check("the token field does not show the token", server["token"] not in json.dumps(connected))

    run.ad("press", "--headed", "--window-id", window, "cmd+1")
    back = wait_for(lambda: next((w for w in windows() if w["id"] == window and w["title"] == TITLE), None))
    run.check("the article tab is in front again", back is not None)
    button = find_ref(snapshot("04-toolbar.json")["data"]["tree"], "combobox", "Atode")
    run.ad("click", "--headed", button)
    popup = wait_for(lambda: popup_window(windows(), pid))
    run.check("the toolbar click opens the popup", popup is not None)
    save_page = wait_for(
        lambda: find_ref(
            run.ad("snapshot", "--window-id", popup, "--compact")["data"]["tree"], "button", "Save this page"
        )
    )
    run.check("the popup has Save this page", save_page is not None)
    run.ad("click", save_page)
    shot = wait_for(
        lambda: s
        if "Saved." in texts((s := run.ad("snapshot", "--window-id", popup, "--compact"))["data"]["tree"])
        else None
    )
    run.check('the popup says "Saved."', bool(shot))
    (run.evidence / "05-saved-popup.json").write_text(json.dumps(shot, indent=2), encoding="utf-8")
    run.ad("screenshot", "--window-id", window, str(run.evidence / "05-saved.png"))
    pushed = wait_for(lambda: article in read_state(state, "server-links.json", []), seconds=20)
    run.check("the server's list holds the page", bool(pushed))
    def synced_popup() -> dict[str, Any] | None:
        shot = run.ad("snapshot", "--window-id", popup, "--compact")
        return shot if any(t.startswith("Synced at") for t in texts(shot["data"]["tree"])) else None

    synced = wait_for(synced_popup)
    run.check('the popup says "Synced at …"', bool(synced))
    (run.evidence / "06-synced-popup.json").write_text(json.dumps(synced, indent=2), encoding="utf-8")
    run.ad("screenshot", "--window-id", window, str(run.evidence / "06-synced.png"))
    (run.evidence / "server-links.json").write_text(
        json.dumps(read_state(state, "server-links.json", []), indent=2), encoding="utf-8"
    )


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
    state = Path(tempfile.mkdtemp(prefix="atode-m5-desktop-"))
    run = Run(binary, EVIDENCE / "acceptance.txt", EVIDENCE)
    permissions = run.ad("permissions")["data"]
    run.note(f"agent-desktop {VERSION}, permissions {json.dumps(permissions)}")
    session = subprocess.Popen(
        ["dart", "run", "acceptance/desktop_session.dart", "--server", str(state)],
        cwd=ROOT / "e2e",
        stdout=subprocess.PIPE,
        stderr=(EVIDENCE / "session.log").open("w"),
        text=True,
        # Its own process group, so a kill also stops the server it starts.
        start_new_session=True,
    )
    try:
        line = session.stdout.readline().split()
        if line[:1] != ["READY"]:
            raise AssertionError(f"The Chrome session did not start: {line}")
        run.note(f"extension {line[1]}, page {line[2]}")
        steps(run, state, line[2])
        run.note("M5-AC10 passed.")
        return 0
    except AssertionError as error:
        run.note(f"M5-AC10 failed: {error}")
        return 1
    finally:
        state.mkdir(parents=True, exist_ok=True)
        (state / "stop").touch()
        try:
            session.wait(timeout=30)
        except subprocess.TimeoutExpired:
            os.killpg(session.pid, signal.SIGKILL)
        shutil.rmtree(state, ignore_errors=True)


if __name__ == "__main__":
    raise SystemExit(main())
