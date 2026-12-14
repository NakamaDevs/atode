"""Print a fingerprint of a GoodLinks library: counts and SHA-256 only (GH-41).

Run it before and after a real import. Equal output proves that the import
changed nothing in GoodLinks. It starts the GoodLinks CLI only with
`link search` and `highlight search`, with an argument list and no shell.
It prints no ID, title, URL, tag, or text.
"""

import argparse
import hashlib
import json
import subprocess
import sys

APP_CLI = "/Applications/GoodLinks.app/Contents/MacOS/CLI/goodlinks"
PAGE = 250


def pages(goodlinks: str, kind: str, sort: str):
    """Yield the objects of every page of `<kind> search`."""
    offset = 0
    while True:
        arguments = [goodlinks, kind, "search", "--sort", sort, "--limit", str(PAGE), "--offset", str(offset)]
        done = subprocess.run(arguments, capture_output=True, text=True, timeout=120, check=False)
        if done.returncode != 0:
            # The error text of GoodLinks holds no library data.
            raise SystemExit(f"goodlinks {kind} search failed with exit code {done.returncode}")
        page = json.loads(done.stdout)
        yield from page["data"]
        if not page.get("hasMore"):
            return
        offset += len(page["data"])


def digest(objects: list[dict]) -> str:
    """SHA-256 of the objects, sorted by ID, with sorted keys."""
    text = json.dumps(sorted(objects, key=lambda o: str(o.get("id"))), sort_keys=True, separators=(",", ":"))
    return hashlib.sha256(text.encode()).hexdigest()


def fingerprint(goodlinks: str) -> dict:
    links = list(pages(goodlinks, "link", "oldest-saved"))
    highlights = list(pages(goodlinks, "highlight", "oldest"))
    return {
        "links": len(links),
        "uniqueLinkIds": len({o.get("id") for o in links}),
        "linksSha256": digest(links),
        "highlights": len(highlights),
        "highlightsSha256": digest(highlights),
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--goodlinks-bin", default=APP_CLI)
    args = parser.parse_args()
    print(json.dumps(fingerprint(args.goodlinks_bin), sort_keys=True))
    return 0


if __name__ == "__main__":
    sys.exit(main())
