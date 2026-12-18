#!/usr/bin/env python3
"""Write the evidence of the real GoodLinks run as counts only (GH41-AC25).

It reads the JSON outputs of the run steps in
docs/specs/gh-41-goodlinks-full-data.md and prints a Markdown table to
standard output. It copies only named counts. It never copies an ID, a
time, a URL, a title, or the text of a warning, so the owner's data
cannot get into the evidence.

Exit 0 when the run passes the plan's checks, 1 when a check fails, and
2 for a usage error. A failed check is also written to standard error.
"""

import argparse
import json
import sys


def load(path):
    with open(path, encoding="utf-8") as file:
        value = json.load(file)
    if not isinstance(value, dict):
        raise ValueError(f"{path}: the JSON is not an object")
    return value


def number(value):
    """A count, or 'missing'. Only an int goes into the evidence."""
    return value if isinstance(value, int) and not isinstance(value, bool) else "missing"


def get(data, *keys):
    for key in keys:
        if not isinstance(data, dict):
            return None
        data = data.get(key)
    return data


def main(argv):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    for name in ("before", "dry-run", "run", "after", "repeat", "production"):
        parser.add_argument(f"--{name}", required=True, metavar="FILE")
    args = parser.parse_args(argv)
    try:
        before = load(args.before)
        dry = load(args.dry_run)
        run = load(args.run)
        after = load(args.after)
        repeat = load(args.repeat)
        production = load(args.production)
    except (OSError, ValueError) as error:
        print(f"goodlinks_run_evidence: {error}", file=sys.stderr)
        return 2

    failures = []
    same = (
        before.get("links") == after.get("links")
        and before.get("linksSha256") == after.get("linksSha256")
        and before.get("highlights") == after.get("highlights")
        and before.get("highlightsSha256") == after.get("highlightsSha256")
    )
    if not same:
        failures.append("the GoodLinks fingerprint changed during the run")
    for name, data in (("dry run", dry), ("run", run), ("second run", repeat)):
        if data.get("end") != "finished":
            failures.append(f"{name} did not finish")
    if dry.get("dryRun") is not True:
        failures.append("the dry-run file is not a dry run")
    if run.get("dryRun") is not False or repeat.get("dryRun") is not False:
        failures.append("the run files are dry runs")
    updated = get(repeat, "attributes", "updated")
    if updated != 0:
        failures.append(f"second run updated {updated} namespace values")
    if repeat.get("new") != 0:
        failures.append(f"second run stored {repeat.get('new')} new links")
    if not isinstance(run.get("articles"), dict):
        failures.append("the run has no article counts: it ran with --no-articles")
    stored_again = get(repeat, "articles", "stored")
    if stored_again != 0:
        failures.append(f"second run stored {stored_again} article texts")

    rows = [
        ("GoodLinks links (before)", number(before.get("links"))),
        ("GoodLinks highlights (before)", number(before.get("highlights"))),
        ("GoodLinks links (after)", number(after.get("links"))),
        ("Fingerprints equal", "yes" if same else "NO"),
        ("Dry run: links read", number(dry.get("read"))),
        ("Dry run: links to send", number(dry.get("toSend"))),
        ("Dry run: duplicate addresses", number(dry.get("duplicateUrls"))),
        ("Run: pages", number(run.get("pages"))),
        ("Run: links read", number(run.get("read"))),
        ("Run: new links", number(run.get("new"))),
        ("Run: links already stored", number(run.get("alreadyStored"))),
        ("Run: skipped, not a web address", number(get(run, "skipped", "notHttp"))),
        ("Run: skipped, not valid", number(get(run, "skipped", "invalid"))),
        ("Run: refused by the server", number(get(run, "skipped", "refused"))),
        ("Run: suspect dates", number(run.get("suspectDates"))),
        ("Run: highlights", number(run.get("highlights"))),
        ("Run: GoodLinks data bytes", number(run.get("attributesBytes"))),
        ("Run: namespace values updated", number(get(run, "attributes", "updated"))),
        ("Run: namespace values unchanged", number(get(run, "attributes", "unchanged"))),
        ("Run: namespace link not found", number(get(run, "attributes", "notFound"))),
        ("Run: namespace values skipped", number(get(run, "attributes", "skipped"))),
        ("Run: article texts found", number(get(run, "articles", "found"))),
        ("Run: article texts stored", number(get(run, "articles", "stored"))),
        ("Run: article texts unchanged", number(get(run, "articles", "unchanged"))),
        ("Run: links with no cached text", number(get(run, "articles", "none"))),
        ("Run: article texts too large", number(get(run, "articles", "tooLarge"))),
        ("Run: articles with no answer from GoodLinks", number(get(run, "articles", "unavailable"))),
        ("Run: article link not found", number(get(run, "articles", "notFound"))),
        ("Run: article text bytes", number(get(run, "articles", "bytes"))),
        ("Run: GoodLinks retries", number(get(run, "retries", "goodlinks"))),
        ("Run: server retries", number(get(run, "retries", "server"))),
        ("Second run: new links", number(repeat.get("new"))),
        ("Second run: namespace values updated", number(get(repeat, "attributes", "updated"))),
        ("Second run: namespace values unchanged", number(get(repeat, "attributes", "unchanged"))),
        ("Second run: article texts stored", number(get(repeat, "articles", "stored"))),
        ("Second run: article texts unchanged", number(get(repeat, "articles", "unchanged"))),
        ("Production: live links", number(production.get("liveLinks"))),
        ("Production: links with GoodLinks data", number(production.get("goodlinksNamespace"))),
        ("Production: article texts", number(production.get("articles"))),
        ("Run: warnings", len(run.get("warnings") or [])),
        ("Second run: warnings", len(repeat.get("warnings") or [])),
    ]
    print("| Count | Value |")
    print("|---|---|")
    for label, value in rows:
        print(f"| {label} | {value} |")
    print()
    print(f"Result: {'FAIL' if failures else 'PASS'}")
    for failure in failures:
        print(f"goodlinks_run_evidence: {failure}", file=sys.stderr)
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
