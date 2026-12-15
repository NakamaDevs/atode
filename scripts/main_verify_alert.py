"""Open, update, or close the alert issue of main-verify.yml (GH-92).

The alert job of .github/workflows/main-verify.yml runs this script after
the verify job, with the result of that job:

- failure, no open alert: open an issue "main verify failed" with the label
  main-verify, assigned to ALERT_ASSIGNEE (GH92-AC5, AC8);
- failure, an open alert: add a comment to it (GH92-AC6);
- success, an open alert: add a comment and close it (GH92-AC7);
- success with no open alert, cancelled, or skipped: change nothing.

The script calls `gh` with the default workflow token (issues: write). That
token cannot add a project item, so the issue is not in the project.

Environment: RESULT, COMMIT, RUN_URL, ALERT_ASSIGNEE, and ALERT_TEST
("true" for an alert test, GH92-AC9). It uses only the standard library.
"""

from __future__ import annotations

import os
import subprocess
import sys

LABEL = "main-verify"
TITLE = "main verify failed"
JOB = "Verify main"
RESULTS = ("success", "failure", "cancelled", "skipped")


def gh(*args: str) -> str:
    """Run gh and return its output. A failed call stops the script."""
    result = subprocess.run(["gh", *args], capture_output=True, text=True, check=False)
    if result.returncode != 0:
        raise SystemExit(f"main_verify_alert: gh {' '.join(args[:2])} failed: {result.stderr.strip()}")
    return result.stdout


def open_alerts() -> list[str]:
    listing = gh("issue", "list", "--label", LABEL, "--state", "open", "--json", "number", "--jq", ".[].number")
    return [line.strip() for line in listing.splitlines() if line.strip()]


def ensure_label() -> None:
    names = gh("label", "list", "--limit", "200", "--json", "name", "--jq", ".[].name").split()
    if LABEL not in names:
        gh("label", "create", LABEL, "--color", "B60205",
           "--description", "The full verify on main failed (GH-92)")


def main() -> int:
    result = os.environ.get("RESULT", "")
    if result not in RESULTS:
        print(f"main_verify_alert: RESULT must be one of {', '.join(RESULTS)}, not {result!r}.", file=sys.stderr)
        return 2
    if result in ("cancelled", "skipped"):
        print(f"The verify job was {result}. The alert does not change.")
        return 0
    commit = os.environ["COMMIT"]
    run_url = os.environ["RUN_URL"]
    test = os.environ.get("ALERT_TEST", "") == "true"
    note = "\n\nThis is an alert test (GH92-AC9). No verify ran, and main is not broken." if test else ""
    alerts = open_alerts()
    if result == "success":
        if not alerts:
            print("The verify job passed. No alert is open.")
            return 0
        number = alerts[0]
        gh("issue", "comment", number, "--body",
           f"The full verify passed on `{commit}`: {run_url}\n\nClosing this alert.")
        gh("issue", "close", number)
        print(f"The verify job passed. Closed alert #{number}.")
        return 0
    if alerts:
        number = alerts[0]
        gh("issue", "comment", number, "--body",
           f"The full verify failed again on `{commit}`.\n\nJob: {JOB}\nRun: {run_url}{note}")
        print(f"The verify job failed. Added a comment to alert #{number}.")
        return 0
    ensure_label()
    body = (
        f"The full verify on main failed (GH-92).\n\n"
        f"Commit: `{commit}`\nJob: {JOB}\nRun: {run_url}\n\n"
        f"Find the failed step in the run. Fix main with a new commit. The next run that passes "
        f"closes this issue. The local verify in the push lock did not catch this failure.{note}"
    )
    url = gh("issue", "create", "--title", TITLE, "--label", LABEL,
             "--assignee", os.environ["ALERT_ASSIGNEE"], "--body", body).strip()
    print(f"The verify job failed. Opened {url}.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
