"""Build the Atode Alfred workflow file (GH28-AC1).

    python scripts/alfred_build.py          # build/alfred/Atode-<version>.alfredworkflow
    python scripts/alfred_build.py version  # the version, for the tag check

A `.alfredworkflow` file is a zip of the workflow folder. This one holds
`info.plist`, `atode.sh`, `front_tab.js`, and `icon.png`. It holds no
binary: the workflow calls the `atode` CLI that the person installed. So
the build needs no macOS, and the release workflow can run it.

The zip is the same for the same files: fixed order and fixed times.
ATODE_ALFRED_OUT replaces build/alfred. The script uses only the standard
library.
"""

from __future__ import annotations

import hashlib
import json
import os
import plistlib
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
APP = ROOT / "apps" / "alfred_workflow"
ICON = ROOT / "apps" / "chrome_extension" / "web" / "icons" / "atode-128.png"

# Name in the zip, source, and Unix mode.
FILES = (
    ("info.plist", APP / "info.plist", 0o644),
    ("atode.sh", APP / "atode.sh", 0o755),
    ("front_tab.js", APP / "front_tab.js", 0o644),
    ("icon.png", ICON, 0o644),
)

# Zip has no time before 1980. A fixed time gives the same file each run.
FIXED_TIME = (2020, 1, 1, 0, 0, 0)


def version() -> str:
    value = json.loads((APP / "workflow.json").read_text(encoding="utf-8")).get("version")
    if not isinstance(value, str) or not value:
        raise SystemExit("apps/alfred_workflow/workflow.json has no version.")
    return value


def check() -> str:
    """Returns the version. Stops when a source file is not fit to ship."""
    wanted = version()
    with (APP / "info.plist").open("rb") as file:
        plist = plistlib.load(file)
    if plist.get("version") != wanted:
        raise SystemExit(
            f"info.plist has version {plist.get('version')!r}, and workflow.json has {wanted!r}. "
            "Set the two to the same version."
        )
    for name, source, _ in FILES:
        if not source.is_file():
            raise SystemExit(f"{source.relative_to(ROOT)} is missing ({name}).")
    return wanted


def build(out: Path) -> Path:
    wanted = check()
    out.mkdir(parents=True, exist_ok=True)
    # Remove only what an earlier run made, never the folder.
    for old in out.glob("Atode-*.alfredworkflow"):
        old.unlink()
    target = out / f"Atode-{wanted}.alfredworkflow"
    with zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as archive:
        for name, source, mode in FILES:
            info = zipfile.ZipInfo(name, FIXED_TIME)
            info.compress_type = zipfile.ZIP_DEFLATED
            info.create_system = 3  # Unix, so the mode is kept.
            info.external_attr = (0o100000 | mode) << 16
            archive.writestr(info, source.read_bytes())
    digest = hashlib.sha256(target.read_bytes()).hexdigest()
    (out / "SHA256SUMS").write_text(f"{digest}  {target.name}\n", encoding="utf-8")
    return target


def main(argv: list[str]) -> int:
    if argv == ["version"]:
        print(version())
        return 0
    if argv:
        print(__doc__, file=sys.stderr)
        return 1
    out = Path(os.environ.get("ATODE_ALFRED_OUT") or ROOT / "build" / "alfred")
    target = build(out)
    print(f"Built {target}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
