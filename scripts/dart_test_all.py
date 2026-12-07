"""Run the tests of every pub workspace member.

Members come from the `workspace:` list in the root pubspec.yaml. Shared
packages under packages/ must stay pure Dart, so their tests run on the VM
and in Chrome. Other members run `dart test` with their own defaults.

The script uses only the standard library, so it runs before `dart pub get`
and on any platform that mise supports.
"""

from __future__ import annotations

import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PURE_PACKAGE_PLATFORMS = "vm,chrome"


def workspace_members(pubspec: str) -> list[str]:
    """Return the members of the `workspace:` key.

    Accepts the inline empty form `workspace: []` and the block list form,
    with or without indent. A block with no entries fails, so a list the
    parser cannot read never looks like "no members".
    """
    lines = pubspec.splitlines()
    for index, line in enumerate(lines):
        match = re.fullmatch(r"workspace:\s*(\[\s*\])?\s*(#.*)?", line)
        if not match:
            continue
        if match.group(1):
            return []
        members: list[str] = []
        for item in lines[index + 1 :]:
            if not item.strip() or item.lstrip().startswith("#"):
                continue
            entry = re.fullmatch(r"\s*-\s+(\S+)\s*(#.*)?", item)
            if not entry:
                break
            members.append(entry.group(1).strip("'\""))
        if not members:
            raise SystemExit("The root `workspace:` block has no entries the script can read.")
        return members
    raise SystemExit("The root pubspec.yaml has no `workspace:` key.")


def unlisted_members(root: Path, members: list[str]) -> list[str]:
    """Return packages and apps that join the workspace but are not listed."""
    listed = {Path(member).as_posix() for member in members}
    found = []
    for pubspec in sorted([*root.glob("packages/*/pubspec.yaml"), *root.glob("apps/*/pubspec.yaml")]):
        text = pubspec.read_text(encoding="utf-8")
        if re.search(r"^resolution:\s*workspace\s*$", text, re.MULTILINE):
            member = pubspec.parent.relative_to(root).as_posix()
            if member not in listed:
                found.append(member)
    return found


def test_command(member: str) -> list[str]:
    command = ["dart", "test"]
    if Path(member).parts[0] == "packages":
        command += ["-p", PURE_PACKAGE_PLATFORMS]
    return command


def main() -> int:
    members = workspace_members((ROOT / "pubspec.yaml").read_text(encoding="utf-8"))
    unlisted = unlisted_members(ROOT, members)
    if unlisted:
        print(f"Not listed in the root workspace: {', '.join(unlisted)}", file=sys.stderr)
        return 1
    if not members:
        print("No workspace members yet; no Dart tests to run.")
        return 0
    failed: list[str] = []
    for member in members:
        directory = ROOT / member
        if not (directory / "test").is_dir():
            if Path(member).parts[0] == "packages":
                print(f"{member}: a shared package needs a test/ directory.", file=sys.stderr)
                failed.append(member)
            else:
                print(f"{member}: no test/ directory, skipped.")
            continue
        command = test_command(member)
        print(f"{member}: {' '.join(command)}", flush=True)
        if subprocess.run(command, cwd=directory, check=False).returncode != 0:
            failed.append(member)
    if failed:
        print(f"Dart tests failed in: {', '.join(failed)}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
