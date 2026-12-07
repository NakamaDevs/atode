"""Build, check, and zip the Atode Chrome extension.

    python scripts/extension_build.py build   # apps/chrome_extension/build/
    python scripts/extension_build.py check   # M3-AC11 checks on the build
    python scripts/extension_build.py zip     # build/atode-chrome-extension-<version>.zip

The script uses only the standard library. `build` needs `dart` on PATH.
"""

from __future__ import annotations

import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
APP = ROOT / "apps" / "chrome_extension"
PERMISSIONS = {"storage", "contextMenus", "activeTab"}


def pubspec_version(pubspec: str) -> str:
    raise NotImplementedError


def inline_scripts(html: str) -> list[str]:
    raise NotImplementedError


def check_build(build: Path, version: str) -> list[str]:
    raise NotImplementedError


def write_zip(build: Path, archive: Path) -> None:
    raise NotImplementedError


def main(argv: list[str]) -> int:
    raise NotImplementedError


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
