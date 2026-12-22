"""Changelogs, release evidence, and the release workflow steps (issue #15).

    python scripts/release.py check
        Changelog format, Unreleased entries, and the evidence scan
        (REL-AC2 to REL-AC6). `mise run verify` runs it as `release:check`.
    python scripts/release.py prepare --component C --version V --ref REF
        The checks before a release (REL-AC8). Writes tag, title, build, and
        assets to $GITHUB_OUTPUT when it is set.
    python scripts/release.py cut --component C --version V --commit SHA \
            --run-url URL [--assets DIR]
        Moves Unreleased under the version and writes build/release/notes.md
        (REL-AC10). Prints the files to attach, one for each line, to
        build/release/files.txt.
    python scripts/release.py sums --assets DIR
        Writes SHA256SUMS in DIR again for every .tar.gz there (GH50-AC4).
    python scripts/release.py push --component C --version V --verified SHA
        Pushes HEAD (the changelog commit) to main, then the tag (REL-AC11).

The script uses only the standard library and `git`.
"""

from __future__ import annotations

import argparse
import datetime as dt
import gzip
import hashlib
import io
import ipaddress
import json
import os
import re
import subprocess
import sys
import time
import tomllib
import zipfile
from collections.abc import Callable
from dataclasses import dataclass, field
from pathlib import Path

import xcode_check

ROOT = Path(__file__).resolve().parent.parent
MAX_FILE_BYTES = 10 * 1024 * 1024
MAX_DIR_BYTES = 25 * 1024 * 1024
VERSION = re.compile(r"^\d+\.\d+\.\d+$")
HEADING = re.compile(r"^## \[(Unreleased|\d+\.\d+\.\d+)\](?: - (\d{4}-\d{2}-\d{2}))?$")


class ReleaseError(Exception):
    """A release step cannot go on."""


# --- components -----------------------------------------------------------


@dataclass
class Component:
    name: str
    title: str
    directory: str
    version_files: list[str]
    tag_prefix: str
    watch: list[str]
    build: str = ""
    assets: list[str] = field(default_factory=list)
    macos_build: str = ""
    macos_assets: list[str] = field(default_factory=list)

    @property
    def changelog(self) -> str:
        return f"{self.directory}/CHANGELOG.md"

    def tag(self, version: str) -> str:
        return f"{self.tag_prefix}{version}"


def load_components(root: Path = ROOT) -> dict[str, Component]:
    data = tomllib.loads((root / "releases.toml").read_text(encoding="utf-8"))
    return {
        name: Component(
            name=name,
            title=entry["title"],
            directory=entry["directory"],
            version_files=list(entry["version_files"]),
            tag_prefix=entry["tag_prefix"],
            watch=list(entry["watch"]),
            build=entry.get("build", ""),
            assets=list(entry.get("assets", [])),
            macos_build=entry.get("macos_build", ""),
            macos_assets=list(entry.get("macos_assets", [])),
        )
        for name, entry in data.get("components", {}).items()
    }


def runtime_workspace_packages(root: Path, pubspec: Path) -> list[str]:
    """The packages/<name> directories named in `dependencies` (not dev)."""
    packages: list[str] = []
    in_dependencies = False
    for line in pubspec.read_text(encoding="utf-8").splitlines():
        if line and not line.startswith((" ", "#")):
            in_dependencies = line.rstrip() == "dependencies:"
            continue
        match = re.match(r"^  ([a-z0-9_]+):", line)
        if in_dependencies and match and (root / "packages" / match.group(1)).is_dir():
            packages.append(f"packages/{match.group(1)}")
    return packages


def read_version(path: Path) -> str | None:
    return version_in(path.name, path.read_text(encoding="utf-8"))


def version_in(name: str, text: str) -> str | None:
    """The version in the text of a pubspec.yaml, a manifest.json, or a Dart file.

    A Dart file gives it in one line, `const <name> = '<version>';` (REL-AC23).
    """
    if name.endswith(".dart"):
        match = re.search(r"^const \w+ = '([^']+)';\s*$", text, re.MULTILINE)
        return match.group(1) if match else None
    if name.endswith(".json"):
        value = json.loads(text).get("version")
        return value if isinstance(value, str) else None
    match = re.search(r"^version:\s*(\S+)\s*$", text, re.MULTILINE)
    return match.group(1) if match else None


# --- changelogs -----------------------------------------------------------


SUBSECTIONS = ("Added", "Changed", "Deprecated", "Removed", "Fixed", "Security")


@dataclass
class Section:
    version: str
    date: str | None
    entries: list[str]
    line: int
    errors: list[str] = field(default_factory=list)
    # The Keep a Changelog subsection of each entry, or None.
    groups: list[str | None] = field(default_factory=list)


def parse_changelog(text: str) -> list[Section]:
    """The `## [...]` sections in order. An entry is a `- ` line plus its
    indented continuation lines. `### Added` and the other Keep a Changelog
    subsections group entries."""
    sections: list[Section] = []
    group: str | None = None
    for number, line in enumerate(text.splitlines(), start=1):
        if line.startswith("## "):
            group = None
            match = HEADING.match(line)
            if not match:
                sections.append(Section("?", None, [], number, [f"line {number}: bad heading {line!r}"]))
            else:
                sections.append(Section(match.group(1), match.group(2), [], number))
            continue
        if not sections:
            continue
        section = sections[-1]
        if line.startswith("### "):
            group = line[4:].strip()
            if group not in SUBSECTIONS:
                section.errors.append(f"line {number}: ### {group} is not one of {', '.join(SUBSECTIONS)}")
        elif line.startswith("- "):
            section.entries.append(line)
            section.groups.append(group)
        elif line.startswith("  ") and line.strip() and section.entries:
            section.entries[-1] += "\n" + line
        elif line.strip():
            section.errors.append(f"line {number}: only `- ` entries and ### subsections go in a section")
    return sections


def render_entries(entries: list[str], groups: list[str | None]) -> list[str]:
    """Entries with no subsection first, then each subsection in the order it
    first appears."""
    lines: list[str] = [e for e, g in zip(entries, groups) if g is None]
    if lines:
        lines.append("")
    order: list[str] = []
    for g in groups:
        if g is not None and g not in order:
            order.append(g)
    for name in order:
        lines += [f"### {name}", "", *[e for e, g in zip(entries, groups) if g == name], ""]
    return lines


def section_markdown(text: str, version: str) -> str:
    section = next(s for s in parse_changelog(text) if s.version == version)
    return "\n".join(render_entries(section.entries, section.groups)).strip("\n")


def _key(version: str) -> tuple[int, ...]:
    return tuple(int(part) for part in version.split("."))


def changelog_errors(text: str) -> list[str]:
    sections = parse_changelog(text)
    errors = [error for section in sections for error in section.errors]
    if not sections or sections[0].version != "Unreleased":
        errors.append("the first section must be ## [Unreleased]")
    seen: set[str] = set()
    previous: str | None = None
    for section in sections:
        if section.version in ("?", "Unreleased"):
            if section.version == "Unreleased" and section is not sections[0]:
                errors.append(f"line {section.line}: ## [Unreleased] must be the first section")
            if section.version == "Unreleased" and section.date:
                errors.append(f"line {section.line}: ## [Unreleased] has no date")
            continue
        if section.date is None:
            errors.append(f"line {section.line}: [{section.version}] needs ' - YYYY-MM-DD'")
        if section.version in seen:
            errors.append(f"line {section.line}: [{section.version}] is there twice")
        elif previous is not None and _key(section.version) >= _key(previous):
            errors.append(f"line {section.line}: [{section.version}] is not newest first")
        seen.add(section.version)
        previous = section.version
    return errors


def unreleased_entries(text: str) -> list[str]:
    sections = parse_changelog(text)
    return list(sections[0].entries) if sections and sections[0].version == "Unreleased" else []


def apply_release(text: str, version: str, date: str, released: list[str]) -> str:
    """Moves the released entries out of Unreleased into a new version
    section, each in its subsection. An entry that is not under Unreleased
    raises ReleaseError; any other Unreleased entry stays."""
    sections = parse_changelog(text)
    if not sections or sections[0].version != "Unreleased":
        raise ReleaseError("the changelog has no ## [Unreleased] section first")
    if any(section.version == version for section in sections):
        raise ReleaseError(f"the changelog already has [{version}]")
    remaining = list(zip(sections[0].entries, sections[0].groups))
    moved: list[tuple[str, str | None]] = []
    for entry in released:
        match = next((pair for pair in remaining if pair[0] == entry), None)
        if match is None:
            raise ReleaseError(f"a released entry is no longer under Unreleased: {entry.splitlines()[0]!r}")
        remaining.remove(match)
        moved.append(match)
    lines = text.splitlines()
    head = "\n".join(lines[: sections[0].line - 1])
    tail = "\n".join(lines[sections[1].line - 1 :]) if len(sections) > 1 else ""
    parts = [head.rstrip("\n"), "", "## [Unreleased]", ""]
    parts += render_entries([e for e, _ in remaining], [g for _, g in remaining])
    parts += [f"## [{version}] - {date}", ""]
    parts += render_entries([e for e, _ in moved], [g for _, g in moved])
    if tail:
        parts.append(tail.rstrip("\n"))
    return "\n".join(parts).lstrip("\n").rstrip("\n") + "\n"


# --- git ------------------------------------------------------------------


def git(root: Path, *args: str, env: dict[str, str] | None = None, check: bool = True) -> subprocess.CompletedProcess[str]:
    return subprocess.run(["git", *args], cwd=root, env=env, check=check, capture_output=True, text=True)


def last_tag(root: Path, component: Component, env: dict[str, str] | None = None) -> str | None:
    listed = git(root, "tag", "--list", f"{component.tag_prefix}*", env=env).stdout.split()
    versions = [t[len(component.tag_prefix) :] for t in listed if VERSION.match(t[len(component.tag_prefix) :])]
    return component.tag(max(versions, key=_key)) if versions else None


def _code_files(names: list[str]) -> list[str]:
    return [name for name in names if name and Path(name).name != "CHANGELOG.md"]


def unreleased_errors(root: Path, env: dict[str, str] | None = None) -> list[str]:
    """REL-AC3: a component whose watched paths changed since its last tag
    needs an Unreleased entry."""
    errors: list[str] = []
    for component in load_components(root).values():
        path = root / component.changelog
        if not path.exists():
            continue
        if unreleased_entries(path.read_text(encoding="utf-8")):
            continue
        released = [sec.version for sec in parse_changelog(path.read_text(encoding="utf-8")) if VERSION.match(sec.version)]
        if released:
            expected = component.tag(max(released, key=_key))
            if git(root, "rev-parse", "--verify", "--quiet", f"refs/tags/{expected}", env=env, check=False).returncode != 0:
                errors.append(
                    f"{component.name}: {component.changelog} names [{released[0]}], but the tag {expected} is not "
                    "here. Run `git fetch --tags`, then check again."
                )
                continue
        tag = last_tag(root, component, env)
        if tag:
            names = git(root, "diff", "--name-only", tag, "--", *component.watch, env=env).stdout.splitlines()
            reason = f"changed since {tag}"
        else:
            names = git(root, "ls-files", "--", *component.watch, env=env).stdout.splitlines()
            reason = "has no release tag yet"
        changed = _code_files(names)
        if changed:
            errors.append(
                f"{component.name}: {component.changelog} has no Unreleased entry, but the component "
                f"{reason} ({len(changed)} files, for example {changed[0]}). Add a `- ` line under ## [Unreleased]."
            )
    return errors


# --- evidence -------------------------------------------------------------

_HEX64 = re.compile(r"(?<![0-9a-fA-F])[0-9a-fA-F]{64}(?![0-9a-fA-F])")
_SHASUM_LINE = re.compile(r"^\s*[0-9a-fA-F]{64}  \S")
_REDACTED = r"<redacted>"
_PATTERNS = [
    ("an Atode API token", re.compile(r"\batode_[A-Za-z0-9_-]{43}(?![A-Za-z0-9_-])")),
    (
        "an Authorization header",
        re.compile(rf"(?i)\bauthorization\s*:\s*(?!{_REDACTED}|bearer\s+{_REDACTED})\S"),
    ),
    ("a bearer token", re.compile(rf"(?i)\bbearer\s+(?!{_REDACTED})(?=[A-Za-z0-9._~+/=-]*\d)[A-Za-z0-9._~+/=-]{{8,}}")),
    ("a cookie", re.compile(rf"(?i)(?:^|[\s<>*])(?:set-)?cookie\s*:\s*(?!{_REDACTED})\S")),
    ("a client secret", re.compile(rf"(?i)client_?secret[\"']?\s*[:=]\s*[\"']?(?!{_REDACTED})[^\s\"'&,]{{4,}}")),
]


# GH-31: candidates for an IP address. ipaddress decides; only a public
# (global) one is a finding, so loopback, private, and documentation addresses
# in local logs stay allowed.
_IPV4 = re.compile(r"(?<![\w.])(?:\d{1,3}\.){3}\d{1,3}(?![\w.])")
_IPV6 = re.compile(r"(?<![\w:])[0-9A-Fa-f]{0,4}(?::[0-9A-Fa-f]{0,4}){2,7}(?![\w:])")


def _has_public_ip(line: str) -> bool:
    for pattern in (_IPV4, _IPV6):
        for match in pattern.finditer(line):
            try:
                address = ipaddress.ip_address(match.group(0))
            except ValueError:
                continue
            if address.is_global:
                return True
    return False


def scan_text(name: str, text: str) -> list[str]:
    """REL-AC6. A finding names the file, the line, and the kind, never the
    value."""
    findings: list[str] = []
    for number, line in enumerate(text.splitlines(), start=1):
        for kind, pattern in _PATTERNS:
            if pattern.search(line):
                findings.append(f"{name}:{number}: holds {kind}")
        if _has_public_ip(line):
            findings.append(f"{name}:{number}: holds a public IP address")
        if _HEX64.search(line):
            lower = line.lower()
            if "sha256" not in lower and "sha-256" not in lower and not _SHASUM_LINE.match(line):
                findings.append(f"{name}:{number}: holds a 64-character hex string (the M7 token has this form)")
    return findings


IMAGES = {".png", ".jpg", ".jpeg", ".webp", ".gif"}
MAX_UNPACKED_BYTES = 64 * 1024 * 1024


def _as_text(data: bytes) -> str | None:
    """Text in UTF-8, UTF-16 with a BOM, or any 8-bit encoding (read as
    Latin-1). None for binary data, which has NUL bytes."""
    if data.startswith((b"\xff\xfe", b"\xfe\xff")):
        try:
            return data.decode("utf-16")
        except UnicodeDecodeError:
            return None
    if b"\x00" in data:
        return None
    try:
        return data.decode("utf-8-sig")
    except UnicodeDecodeError:
        return data.decode("latin-1")


def scan_bytes(data: bytes, label: str, name: str) -> list[str]:
    """REL-AC6. Reads text, gzip, and zip. Refuses any other binary file
    except an image, so the scan fails closed."""
    if data.startswith(b"\x1f\x8b"):
        try:
            unpacked = gzip.GzipFile(fileobj=io.BytesIO(data)).read(MAX_UNPACKED_BYTES + 1)
        except (OSError, EOFError):
            return [f"{label}: cannot scan this gzip file. Commit the text, or a zip."]
        if len(unpacked) > MAX_UNPACKED_BYTES:
            return [f"{label}: unpacks to more than 64 MiB."]
        return scan_bytes(unpacked, f"{label}!", name.removesuffix(".gz"))
    if data.startswith(b"PK"):
        try:
            archive = zipfile.ZipFile(io.BytesIO(data))
        except zipfile.BadZipFile:
            return [f"{label}: cannot scan this file (a broken zip)."]
        findings: list[str] = []
        with archive:
            for member in archive.infolist():
                if member.is_dir():
                    continue
                if member.file_size > MAX_UNPACKED_BYTES:
                    findings.append(f"{label}!{member.filename}: unpacks to more than 64 MiB.")
                    continue
                findings += scan_bytes(archive.read(member), f"{label}!{member.filename}", member.filename)
        return findings
    text = _as_text(data)
    if text is not None:
        return scan_text(label, text)
    if Path(name).suffix.lower() in IMAGES:
        return []
    return [f"{label}: cannot scan this file (not text, gzip, zip, or an image). Convert it to UTF-8 text or zip it."]


def scan_file(path: Path, label: str) -> list[str]:
    return scan_bytes(path.read_bytes(), label, path.name)


def evidence_errors(folder: Path) -> list[str]:
    """REL-AC5 and REL-AC6 for one evidence/<tag> directory."""
    label = f"evidence/{folder.name}"
    if not folder.is_dir():
        return [f"{label} is missing. Commit the evidence for this release there first."]
    errors: list[str] = []
    files = sorted(folder.iterdir())
    for entry in files:
        if entry.is_dir():
            errors.append(f"{label}/{entry.name}: no subdirectories. Zip them.")
    regular = [entry for entry in files if entry.is_file()]
    names = {entry.name for entry in regular}
    if "NOTES.md" not in names:
        errors.append(f"{label} has no NOTES.md.")
    if not names - {"NOTES.md"}:
        errors.append(f"{label} has no evidence file next to NOTES.md.")
    total = 0
    for entry in regular:
        size = entry.stat().st_size
        total += size
        if size > MAX_FILE_BYTES:
            errors.append(f"{label}/{entry.name} is larger than 10 MiB.")
        errors += scan_file(entry, f"{label}/{entry.name}")
    if total > MAX_DIR_BYTES:
        errors.append(f"{label} is larger than 25 MiB.")
    return errors


# --- commands -------------------------------------------------------------


def version_file_errors(root: Path, component: Component) -> list[str]:
    """REL-AC23. Each version file holds the version of the first one."""
    first, *others = component.version_files
    expected = read_version(root / first)
    errors = []
    for file in others:
        found = read_version(root / file) if (root / file).exists() else None
        if found != expected:
            errors.append(
                f"{component.name}: {file} has version {found!r}, but {first} has {expected!r}. Bump every version file."
            )
    return errors


def check(root: Path, env: dict[str, str] | None = None) -> list[str]:
    errors: list[str] = []
    for component in load_components(root).values():
        path = root / component.changelog
        if not path.exists():
            errors.append(f"{component.name}: {component.changelog} is missing.")
            continue
        errors += [f"{component.changelog}: {e}" for e in changelog_errors(path.read_text(encoding="utf-8"))]
        errors += version_file_errors(root, component)
    errors += unreleased_errors(root, env)
    evidence = root / "evidence"
    ignored = git(root, "ls-files", "--others", "--ignored", "--exclude-standard", "--", "evidence", env=env, check=False)
    for name in ignored.stdout.splitlines():
        errors.append(f"{name} is ignored by .gitignore, so it will not be committed or attached.")
    if evidence.is_dir():
        for entry in sorted(evidence.iterdir()):
            if entry.is_dir():
                errors += evidence_errors(entry)
            elif entry.name != "README.md":
                errors.append(f"evidence/{entry.name}: put evidence in evidence/<tag>/.")
    return errors


def prepare(root: Path, name: str, version: str, ref: str, env: dict[str, str] | None = None) -> list[str]:
    """REL-AC8."""
    errors: list[str] = []
    if ref != "refs/heads/main":
        errors.append(f"releases start from main, not {ref}.")
    components = load_components(root)
    if name not in components:
        return errors + [f"unknown component {name!r}. releases.toml has: {', '.join(sorted(components))}."]
    component = components[name]
    if not VERSION.match(version):
        return errors + [f"version {version!r} is not MAJOR.MINOR.PATCH."]
    for file in component.version_files:
        found = read_version(root / file)
        if found != version:
            errors.append(f"{file} has version {found!r}, not {version!r}. Bump it in a commit first.")
    tag = component.tag(version)
    if git(root, "rev-parse", "--verify", "--quiet", f"refs/tags/{tag}", env=env, check=False).returncode == 0:
        errors.append(f"tag {tag} exists.")
    text = (root / component.changelog).read_text(encoding="utf-8")
    errors += [f"{component.changelog}: {e}" for e in changelog_errors(text)]
    if any(section.version == version for section in parse_changelog(text)):
        errors.append(f"{component.changelog} already has [{version}].")
    if not unreleased_entries(text):
        errors.append(f"{component.changelog}: Unreleased has no entry, so the release has no notes.")
    errors += evidence_errors(root / "evidence" / tag)
    return errors


def write_sums(assets: Path) -> bool:
    """GH50-AC4. Write SHA256SUMS again: its files, and every .tar.gz next to it.

    The Linux build writes SHA256SUMS before the macOS archive exists, so the
    publish job runs this after it has every archive. A file that SHA256SUMS
    names already stays in it, whatever its type, and must be there. Returns
    False, and changes nothing, when the folder has no SHA256SUMS.
    """
    sums = sorted(assets.rglob("SHA256SUMS")) if assets.is_dir() else []
    if not sums:
        return False
    for path in sums:
        folder = path.parent
        names = {line.split(maxsplit=1)[1].strip().lstrip("*") for line in path.read_text(encoding="utf-8").splitlines() if len(line.split(maxsplit=1)) == 2}
        for name in sorted(names):
            if Path(name).name != name or not (folder / name).is_file():
                raise ReleaseError(f"SHA256SUMS names {name!r}, but that file is not in the assets.")
        # The macOS job adds .tar.gz archives (#50) and the .dmg of the
        # desktop app (#30), and the iOS simulator .zip of the mobile app (#19).
        names |= {p.name for p in folder.iterdir() if p.is_file() and p.name.endswith((".tar.gz", ".dmg", "-ios-simulator.zip"))}
        lines = [f"{hashlib.sha256((folder / name).read_bytes()).hexdigest()}  {name}\n" for name in sorted(names)]
        path.write_text("".join(lines), encoding="utf-8")
    return True


def release_files(root: Path, tag: str, assets: Path | None) -> list[Path]:
    files = sorted(p for p in (root / "evidence" / tag).iterdir() if p.is_file() and p.name != "NOTES.md")
    if assets and assets.is_dir():
        files += sorted(p for p in assets.rglob("*") if p.is_file())
    names = [p.name for p in files]
    duplicates = sorted({n for n in names if names.count(n) > 1})
    if duplicates:
        raise ReleaseError(f"two release files have the same name: {', '.join(duplicates)}")
    return files


def cut(root: Path, name: str, version: str, date: str, commit: str, run_url: str, assets: Path | None) -> Path:
    """REL-AC10."""
    component = load_components(root)[name]
    path = root / component.changelog
    text = path.read_text(encoding="utf-8")
    released = unreleased_entries(text)
    if not released:
        raise ReleaseError(f"{component.changelog}: Unreleased has no entry.")
    moved = apply_release(text, version, date, released)
    path.write_text(moved, encoding="utf-8")
    tag = component.tag(version)
    files = release_files(root, tag, assets)
    evidence = root / "evidence" / tag
    lines = ["## Changes", "", section_markdown(moved, version), "", (evidence / "NOTES.md").read_text(encoding="utf-8").strip(), ""]
    lines += ["## Files", ""]
    for file in files:
        source = "evidence" if file.parent == evidence else "built by the release workflow"
        lines.append(f"- `{file.name}` ({source})")
    lines += [
        "",
        f"Verified commit `{commit[:12]}`. The tag adds the changelog commit on top of it. "
        f"Release workflow run: {run_url}",
        "",
    ]
    out = root / "build" / "release"
    out.mkdir(parents=True, exist_ok=True)
    notes = out / "notes.md"
    notes.write_text("\n".join(lines), encoding="utf-8")
    (out / "files.txt").write_text("".join(f"{file}\n" for file in files), encoding="utf-8")
    return notes


def push_release(
    root: Path, name: str, version: str, verified: str, commit: str,
    env: dict[str, str] | None = None, attempts: int = 3,
) -> str:
    """REL-AC11. Pushes `commit` to main, or the same changelog move on top
    of a newer main. Then pushes the tag on `commit`. Returns what main got."""
    component = load_components(root)[name]
    parent = git(root, "rev-parse", f"{commit}^", env=env).stdout.strip()
    if parent != git(root, "rev-parse", verified, env=env).stdout.strip():
        raise ReleaseError(f"the changelog commit {commit[:12]} is not on top of the verified commit {verified[:12]}.")
    released_text = git(root, "show", f"{commit}:{component.changelog}", env=env).stdout
    section = next(s for s in parse_changelog(released_text) if s.version == version)
    message = git(root, "log", "-1", "--format=%B", commit, env=env).stdout
    target = commit
    for attempt in range(1, attempts + 1):
        pushed = git(root, "push", "--quiet", "origin", f"{target}:refs/heads/main", env=env, check=False)
        if pushed.returncode == 0:
            break
        moved = any(word in pushed.stderr for word in ("rejected", "non-fast-forward", "fetch first"))
        if not moved:
            raise ReleaseError(f"the push to main failed: {pushed.stderr.strip()}")
        if attempt == attempts:
            raise ReleaseError(f"main moved {attempts} times during the push. Start the release again.")
        # main moved: make the same changelog move on the new main, in a merge
        # commit whose parents are the new main and `commit`. main then holds
        # the tagged commit, so a plain fetch gets the tag, and no other
        # commit goes under the tag.
        git(root, "fetch", "--quiet", "origin", "main", env=env)
        base = git(root, "rev-parse", "FETCH_HEAD", env=env).stdout.strip()
        git(root, "checkout", "--quiet", "--detach", base, env=env)
        path = root / component.changelog
        path.write_text(
            apply_release(path.read_text(encoding="utf-8"), version, section.date or "", section.entries),
            encoding="utf-8",
        )
        git(root, "add", component.changelog, env=env)
        tree = git(root, "write-tree", env=env).stdout.strip()
        target = git(root, "commit-tree", tree, "-p", base, "-p", commit, "-m", message.strip(), env=env).stdout.strip()
        git(root, "checkout", "--quiet", "--detach", target, env=env)
    tag = component.tag(version)
    git(root, "push", "--quiet", "origin", f"{commit}:refs/tags/{tag}", env=env)
    return target


def _output(values: dict[str, str]) -> None:
    path = os.environ.get("GITHUB_OUTPUT")
    if not path:
        return
    with open(path, "a", encoding="utf-8") as handle:
        for key, value in values.items():
            if "\n" in value:
                handle.write(f"{key}<<ATODE_EOF\n{value}\nATODE_EOF\n")
            else:
                handle.write(f"{key}={value}\n")


# --- dispatch (#78) -------------------------------------------------------

Gh = Callable[[list[str]], subprocess.CompletedProcess]
RUN_FIELDS = "databaseId,status,headSha,url"
# The label of the macOS jobs in release.yml, and the image that the README of
# actions/runner-images gives for it (GH-124).
MACOS_LABEL = "xcode-27"
MACOS_IMAGE = "xcode-27-arm64"


def gh_cli(args: list[str]) -> subprocess.CompletedProcess[str]:
    """Runs gh. `run watch` writes to the terminal; other calls are captured."""
    capture = args[:2] != ["run", "watch"]
    return subprocess.run(["gh", *args], capture_output=capture, text=True, check=False)


def release_runs(gh: Gh) -> tuple[list[dict], str | None]:
    listed = gh(["run", "list", "--workflow", "release.yml", "--limit", "20", "--json", RUN_FIELDS])
    if listed.returncode != 0:
        return [], f"gh run list failed: {listed.stderr.strip()}"
    return json.loads(listed.stdout or "[]"), None


def macos_images(gh: Gh) -> tuple[str | None, str | None]:
    """The current version of the macOS image, and the version of a newer
    image in deployment. None means not known, or no such image.

    actions/runner-images makes a pre-release when a deployment starts, and
    changes it to a full release when the deployment is complete.
    """
    listed = gh([
        "api", "repos/actions/runner-images/releases?per_page=100",
        "--jq", "[.[] | {tag_name, prerelease}]",
    ])
    if listed.returncode != 0:
        return None, None
    current: list[str] = []
    deploying: list[str] = []
    try:
        for entry in json.loads(listed.stdout):
            image, _, version = entry["tag_name"].partition("/")
            if image == MACOS_IMAGE and xcode_check.image_date(version):
                (deploying if entry["prerelease"] else current).append(version)
    except (ValueError, TypeError, KeyError):
        return None, None
    # A version is a date and a build number, both with a fixed width.
    newest = max(current, default=None)
    if newest is None:
        return None, None
    return newest, max((v for v in deploying if v > newest), default=None)


def macos_image_errors(gh: Gh, today: dt.date) -> list[str]:
    """GH124-AC1: the reason that the image check of the run would fail."""
    current, deploying = macos_images(gh)
    if current is None:
        print(
            f"release:dispatch: the version of the {MACOS_LABEL} image is not known. "
            "The run checks the age of the image.",
            file=sys.stderr,
        )
        return []
    first = xcode_check.first_day(xcode_check.image_date(current))
    if today < first:
        return [
            f"The {MACOS_LABEL} image {current} is less than 7 days old. "
            f"The release can run from {first} (UTC)."
        ]
    if deploying:
        first = xcode_check.first_day(xcode_check.image_date(deploying))
        if today < first:
            print(
                f"release:dispatch: GitHub deploys the {MACOS_LABEL} image {deploying} now. "
                f"The run stops if it gets this image before {first} (UTC).",
                file=sys.stderr,
            )
    return []


def dispatch_errors(
    root: Path, name: str, version: str, gh: Gh, env: dict[str, str] | None = None, today: dt.date | None = None
) -> tuple[list[str], list[dict]]:
    """REL-AC19 to REL-AC21, GH124-AC1: every reason that the release run
    would fail on its inputs or its macOS image, and the Release runs that exist now."""
    fetch = git(root, "fetch", "--quiet", "--tags", "origin", env=env, check=False)
    if fetch.returncode != 0:
        return [f"git fetch failed: {fetch.stderr.strip()}"], []
    errors: list[str] = []
    dirty = git(root, "status", "--porcelain", "--untracked-files=all", env=env).stdout.splitlines()
    for line in dirty:
        errors.append(f"{line[3:]} is not committed. Commit it, or remove it.")
    head = git(root, "rev-parse", "HEAD", env=env).stdout.strip()
    main = git(root, "rev-parse", "origin/main", env=env).stdout.strip()
    if head != main:
        ahead = int(git(root, "rev-list", "--count", "origin/main..HEAD", env=env).stdout)
        behind = int(git(root, "rev-list", "--count", "HEAD..origin/main", env=env).stdout)
        if ahead:
            noun = "commit that is" if ahead == 1 else "commits that are"
            errors.append(f"HEAD has {ahead} {noun} not on origin/main. Push first.")
        if behind:
            errors.append(f"HEAD is {behind} commits behind origin/main. Rebase on origin/main first.")
    components = load_components(root)
    if name not in components:
        errors.append(f"unknown component {name!r}. releases.toml has: {', '.join(sorted(components))}.")
    else:
        for file in components[name].version_files:
            shown = git(root, "show", f"origin/main:{file}", env=env, check=False)
            found = version_in(file, shown.stdout) if shown.returncode == 0 else None
            if found != version:
                errors.append(f"origin/main has {file} at version {found!r}, not {version!r}. Push the bump first.")
        if head == main and not dirty:
            errors += prepare(root, name, version, "refs/heads/main", env)
            errors += [f"release:check: {e}" for e in check(root, env)]
        if components[name].macos_build:
            errors += macos_image_errors(gh, today or dt.datetime.now(dt.UTC).date())
    runs, failed = release_runs(gh)
    if failed:
        errors.append(failed)
    for run in runs:
        if run.get("status") != "completed":
            errors.append(f"Release run {run.get('url')} is {run.get('status')}. Wait until it ends.")
    return list(dict.fromkeys(errors)), runs


def dispatch(
    root: Path,
    name: str,
    version: str,
    gh: Gh = gh_cli,
    env: dict[str, str] | None = None,
    sleep: Callable[[float], None] = time.sleep,
    today: dt.date | None = None,
) -> int:
    """REL-AC22: checks, starts release.yml on main, prints the run, and
    returns the result of the run."""
    errors, runs = dispatch_errors(root, name, version, gh, env, today)
    if errors:
        for error in errors:
            print(f"release:dispatch: {error}", file=sys.stderr)
        print(f"release:dispatch: started no run. Fix the {len(errors)} problem(s) above.", file=sys.stderr)
        return 1
    known = {run.get("databaseId") for run in runs}
    sha = git(root, "rev-parse", "origin/main", env=env).stdout.strip()
    started = gh(["workflow", "run", "release.yml", "--ref", "main", "-f", f"component={name}", "-f", f"version={version}"])
    if started.returncode != 0:
        print(f"release:dispatch: gh workflow run failed: {started.stderr.strip()}", file=sys.stderr)
        return 1
    run: dict | None = None
    for _ in range(30):
        found, _failed = release_runs(gh)
        run = next((r for r in found if r.get("databaseId") not in known and r.get("headSha") == sha), None)
        if run:
            break
        sleep(2)
    if run is None:
        print("release:dispatch: the run started, but it is not in gh run list yet. Find it there.", file=sys.stderr)
        return 1
    tag = load_components(root)[name].tag(version)
    print(f"release:dispatch: {tag} started: {run['url']}", flush=True)
    watched = gh(["run", "watch", str(run["databaseId"]), "--exit-status", "--interval", "60"])
    if watched.returncode != 0:
        print(f"release:dispatch: {tag} failed: {run['url']}", file=sys.stderr)
        return 1
    print(f"release:dispatch: {tag} passed: {run['url']}")
    return 0


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(prog="release.py")
    sub = parser.add_subparsers(dest="command", required=True)
    sub.add_parser("check")
    dispatch_parser = sub.add_parser("dispatch")
    dispatch_parser.add_argument("component")
    dispatch_parser.add_argument("version")
    sums = sub.add_parser("sums")
    sums.add_argument("--assets", type=Path, required=True)
    for command in ("prepare", "cut", "push"):
        p = sub.add_parser(command)
        p.add_argument("--component", required=True)
        p.add_argument("--version", required=True)
        if command == "prepare":
            p.add_argument("--ref", required=True)
        if command == "cut":
            p.add_argument("--commit", required=True)
            p.add_argument("--run-url", required=True)
            p.add_argument("--assets", type=Path)
        if command == "push":
            p.add_argument("--verified", required=True)
    args = parser.parse_args(argv)
    root = Path(git(Path.cwd(), "rev-parse", "--show-toplevel").stdout.strip())
    try:
        if args.command == "dispatch":
            return dispatch(root, args.component, args.version)
        if args.command == "check":
            errors = check(root)
            for error in errors:
                print(f"release:check: {error}", file=sys.stderr)
            if not errors:
                print(f"release:check: {len(load_components(root))} components passed.")
            return 1 if errors else 0
        if args.command == "prepare":
            errors = prepare(root, args.component, args.version, args.ref)
            for error in errors:
                print(f"::error::{error}", file=sys.stderr)
            if errors:
                return 1
            component = load_components(root)[args.component]
            _output({
                "tag": component.tag(args.version),
                "title": f"{component.title} {args.version}",
                "build": component.build,
                "assets": "\n".join(component.assets),
                "macos_build": component.macos_build,
                "macos_assets": "\n".join(component.macos_assets),
            })
            print(f"{component.tag(args.version)} is ready.")
            return 0
        if args.command == "sums":
            wrote = write_sums(args.assets)
            print("Wrote SHA256SUMS." if wrote else "No SHA256SUMS in the assets; nothing to do.")
            return 0
        if args.command == "cut":
            today = dt.datetime.now(dt.UTC).date().isoformat()
            print(cut(root, args.component, args.version, today, args.commit, args.run_url, args.assets))
            return 0
        head = git(root, "rev-parse", "HEAD").stdout.strip()
        print(push_release(root, args.component, args.version, args.verified, head))
        return 0
    except ReleaseError as error:
        print(f"::error::{error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
