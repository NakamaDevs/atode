#!/usr/bin/env python3
"""Check a reviewed solo branch tip before Git publishes it."""

import argparse
import platform
import re
import subprocess
import sys

NOTES_REF = "kaicho-solo-review"
OBJECT_ID = re.compile(r"[0-9a-f]{40}|[0-9a-f]{64}")


def git(*arguments):
    return subprocess.check_output(["git", *arguments], text=True).strip()


def checked_head():
    head = git("rev-parse", "--verify", "HEAD^{commit}")
    if git("status", "--porcelain", "--untracked-files=all"):
        raise ValueError("Use a clean worktree so the checks match the pushed commit.")
    return head


def record_review(base, reviewer, evidence):
    head = checked_head()
    revision = git("rev-parse", "--verify", "--end-of-options", f"{base}^{{commit}}")
    subprocess.run(["git", "merge-base", "--is-ancestor", revision, head], check=True)
    if revision == head or not all(value.strip() and len(value.splitlines()) == 1 for value in (reviewer, evidence)):
        raise ValueError("Provide a different review base, a reviewer, and a one-line evidence reference.")
    note = f"Base: {revision}\nReviewer: {reviewer.strip()}\nEvidence: {evidence.strip()}"
    subprocess.run(["git", "notes", f"--ref={NOTES_REF}", "add", "-f", "-m", note, head], check=True)
    print(f"Recorded review for {revision}..{head}.")


def branch_updates(lines):
    for line in lines:
        fields = line.split()
        if len(fields) != 4 or not all(OBJECT_ID.fullmatch(value) for value in fields[1::2]):
            raise ValueError("Git sent an invalid pre-push update.")
        _, local, remote_ref, remote = fields
        if remote_ref.startswith("refs/heads/") and local.strip("0"):
            yield local, remote


def check_push(lines):
    updates = list(branch_updates(lines))
    if not updates:
        return
    expected = checked_head()
    if any(local != expected for local, _ in updates):
        raise ValueError("Push only the checked-out commit. Push other branch tips separately.")
    note = git("notes", f"--ref={NOTES_REF}", "show", expected).splitlines()
    if len(note) != 3 or not all(
        line.startswith(prefix) and line[len(prefix):].strip()
        for line, prefix in zip(note, ("Base: ", "Reviewer: ", "Evidence: "))
    ):
        raise ValueError("Record the final-diff review for this commit before pushing.")
    base = note[0].removeprefix("Base: ")
    if base == expected or not OBJECT_ID.fullmatch(base):
        raise ValueError("The review note must identify a different base commit.")
    subprocess.run(["git", "merge-base", "--is-ancestor", base, expected], check=True)
    for _, remote in updates:
        if remote.strip("0"):
            subprocess.run(["git", "merge-base", "--is-ancestor", base, remote], check=True)
    subprocess.run(["mise", "run", "verify"], check=True)
    subprocess.run(
        ["mise", "exec", "--", "gitleaks", "git", "--redact", "--no-banner", f"--log-opts={expected}"],
        check=True,
    )
    if checked_head() != expected:
        raise ValueError("The checked-out revision changed during validation.")
    print(f"Verified {expected} on {platform.system()} {platform.machine()}.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    check = commands.add_parser("check")
    check.add_argument("remote")
    check.add_argument("url")
    record = commands.add_parser("record-review")
    record.add_argument("--base", required=True)
    record.add_argument("--reviewer", required=True)
    record.add_argument("--evidence", required=True)
    options = parser.parse_args()
    try:
        if options.command == "check":
            check_push(sys.stdin)
        else:
            record_review(options.base, options.reviewer, options.evidence)
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        print(f"Solo validation failed: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
