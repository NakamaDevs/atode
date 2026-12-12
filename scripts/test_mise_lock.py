"""Static checks of mise.lock against mise.toml (GH-4). Run with `mise run scripts:test`.

Every pinned tool must install in locked mode (`MISE_LOCKED=1`) on each
platform in `lockfile_platforms`. These checks read the files only; they do
not download anything.
"""

from __future__ import annotations

import re
import tomllib
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CHECKSUM = re.compile(r"^sha256:[0-9a-f]{64}$")


def load(name: str) -> dict:
    return tomllib.loads((ROOT / name).read_text(encoding="utf-8"))


def lock_key(tool: str) -> str:
    """The mise.lock key of a mise.toml tool: `http:dart[url=...]` locks as `http:dart`."""
    return tool.split("[", 1)[0]


class MiseLockTest(unittest.TestCase):
    def setUp(self) -> None:
        self.config = load("mise.toml")
        self.lock = load("mise.lock")
        self.platforms = self.config["settings"]["lockfile_platforms"]

    def entry(self, tool: str, version: str) -> dict:
        entries = self.lock.get("tools", {}).get(lock_key(tool), [])
        for entry in entries:
            if entry.get("version") == version:
                return entry
        self.fail(f"mise.lock has no entry for {lock_key(tool)}@{version}")

    def entries(self, tool: str, version: str) -> list[dict]:
        found = [e for e in self.lock.get("tools", {}).get(lock_key(tool), []) if e.get("version") == version]
        if not found:
            self.fail(f"mise.lock has no entry for {lock_key(tool)}@{version}")
        return found

    def test_gh4_ac1_every_tool_is_locked_for_every_platform(self) -> None:
        self.assertEqual(sorted(self.platforms), ["linux-x64", "macos-arm64"])
        for tool, value in self.config["tools"].items():
            # A tool with options is a table with a `version` key (#36).
            version = value["version"] if isinstance(value, dict) else value
            entries = self.entries(tool, version)
            for platform in self.platforms:
                with self.subTest(tool=lock_key(tool), platform=platform):
                    # A tool with an option for each platform has one entry
                    # for each platform (#36).
                    locked = next(
                        (e[f"platforms.{platform}"] for e in entries if f"platforms.{platform}" in e),
                        None,
                    )
                    self.assertIsNotNone(locked, "no platform entry")
                    self.assertRegex(locked.get("checksum", ""), CHECKSUM)
                    self.assertTrue(locked.get("url", "").startswith("https://"))

    def test_gh4_ac2_prek_urls_are_the_release_archives(self) -> None:
        version = self.config["tools"]["prek"]
        entry = self.entry("prek", version)
        self.assertEqual(entry["backend"], "aqua:j178/prek")
        base = f"https://github.com/j178/prek/releases/download/v{version}"
        expected = {
            "linux-x64": f"{base}/prek-x86_64-unknown-linux-gnu.tar.gz",
            "macos-arm64": f"{base}/prek-aarch64-apple-darwin.tar.gz",
        }
        for platform, url in expected.items():
            with self.subTest(platform=platform):
                self.assertEqual(entry[f"platforms.{platform}"]["url"], url)


if __name__ == "__main__":
    unittest.main()
