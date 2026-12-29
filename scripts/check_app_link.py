"""Checks the App Link host of a built APK or App Bundle (#22).

Usage: python scripts/check_app_link.py FILE

The App Link of a release names atode.nakamadevs.com only. The test build of
scripts/mobile_sign_in_e2e.py names a local host, and it must never become a
release. The check reads the manifest inside FILE: it must hold the
production host, and no `localhost` and no IP address.
"""

from __future__ import annotations

import re
import sys
import zipfile

HOST = "atode.nakamadevs.com"
# The manifest of an APK, and the one of an App Bundle.
ENTRIES = ("AndroidManifest.xml", "base/manifest/AndroidManifest.xml")
LOCAL = re.compile(r"localhost|(?<![\d.])\d{1,3}(?:\.\d{1,3}){3}(?![\d.])")


def problem(path: str) -> str | None:
    """Why the manifest in [path] is not one of a release, or None."""
    try:
        with zipfile.ZipFile(path) as archive:
            entry = next((name for name in ENTRIES if name in archive.namelist()), None)
            if entry is None:
                return "it has no AndroidManifest.xml"
            data = archive.read(entry)
    except (OSError, zipfile.BadZipFile) as error:
        return f"it cannot be read: {error}"
    # The compiled manifest keeps its text as UTF-8 or as UTF-16. The odd
    # offset finds UTF-16 text that does not start on an even byte.
    texts = [data.decode("latin-1"), *(data[start:].decode("utf-16-le", "replace") for start in (0, 1))]
    for text in texts:
        if found := LOCAL.search(text):
            return f"its manifest names the local host {found.group()}"
    if not any(HOST in text for text in texts):
        return f"its manifest does not name {HOST}"
    return None


def main() -> int:
    if len(sys.argv) != 2:
        print("Usage: python scripts/check_app_link.py FILE", file=sys.stderr)
        return 64
    if reason := problem(sys.argv[1]):
        print(f"check_app_link.py: {sys.argv[1]} is not a release build: {reason}.", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
