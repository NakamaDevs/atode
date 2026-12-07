"""M3-AC14: drive the real Chrome UI with agent-desktop 1.3.1 on macOS.

    AGENT_DESKTOP=/path/to/agent-desktop python scripts/acceptance_desktop.py

See docs/specs/m3-chrome-extension.md for the steps it proves.
"""

from __future__ import annotations

import sys
from typing import Any


def find_ref(tree: dict[str, Any], role: str, name: str) -> str | None:
    raise NotImplementedError


def find_refs(tree: dict[str, Any], role: str, name: str) -> list[str]:
    raise NotImplementedError


def texts(tree: dict[str, Any]) -> list[str]:
    raise NotImplementedError


def popup_window(windows: list[dict[str, Any]], pid: int) -> str | None:
    raise NotImplementedError


def main() -> int:
    raise NotImplementedError


if __name__ == "__main__":
    raise SystemExit(main())
