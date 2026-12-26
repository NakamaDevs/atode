"""Render the pages of site/ into a folder, for scripts/site-build.sh (GH-148).

A page starts with the lines "title:" and "description:", then an empty line
and the content of <main>. site/_layout.html has the top bar and the footer.
The versions, the changelog, and the table of shared packages come from the
repository, so a page never holds a version that a person must update.
"""

from __future__ import annotations

import html
import re
import sys
import tomllib
from collections.abc import Iterator
from datetime import date
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SITE = ROOT / "site"
ISSUES = "https://github.com/NakamaDevs/atode/issues"
RELEASE = re.compile(r"## \[([^\]]+)\](?: - (\d{4}-\d\d-\d\d))?")
# An entry in one of these subsections gets the label. Without it, an entry
# under "### Removed" reads as if the feature is still there.
LABELS = {"Fixed": "Fix", "Removed": "Removed", "Security": "Security"}
APPS = {
    "Extension": "apps/chrome_extension",
    "Web": "apps/web",
    "Desktop": "apps/desktop",
    "Mobile": "apps/mobile",
    "CLI": "packages/atode_cli",
    "Server": "packages/atode_server",
}
SHARED = {
    "atode_core": "The link model, and the rules for URLs and merges",
    "atode_client": "The generated client that calls the server",
    "atode_sync": "The contracts for stores and sync",
    "atode_local": "The local store and the sync loop",
    "atode_local_io": "The file store for large libraries",
    "atode_backup": "The backup format and the restore plan",
    "atode_mcp": "The tools for AI assistants",
    "atode_cli": "The command-line program, also a library",
    "atode_theme": "The Flutter theme and the list that keeps its place",
}


def inline(text: str) -> str:
    """One changelog entry as HTML: inline code, links, and issue numbers."""
    parts = re.split(r"(`[^`]+`)", text)
    for index, part in enumerate(parts):
        if index % 2:
            parts[index] = f"<code>{html.escape(part[1:-1])}</code>"
            continue
        part = html.escape(part, quote=False)
        part = re.sub(r"\[([^\]]+)\]\((https://[^)\s]+)\)", r'<a href="\2">\1</a>', part)
        parts[index] = re.sub(r"(?<![\w/&])#(\d+)\b", rf'<a href="{ISSUES}/\1">#\1</a>', part)
    return "".join(parts)


def releases(source: str) -> Iterator[tuple[str, str | None, list[str]]]:
    """Yield the version, the date, and the entries of each release."""
    for block in re.split(r"^(?=## \[)", source, flags=re.M)[1:]:
        heading, _, body = block.partition("\n")
        match = RELEASE.fullmatch(heading.strip())
        if not match:
            raise ValueError(f"not a release heading: {heading}")
        label = ""
        entries: list[str] = []
        for line in body.splitlines():
            if line.startswith("### "):
                label = LABELS.get(line[4:].strip(), "")
            elif line.startswith("- "):
                entries.append((f"{label}: " if label else "") + line[2:].strip())
            elif line.strip():
                if not entries:
                    raise ValueError(f"text outside an entry: {line}")
                entries[-1] += " " + line.strip()
        yield match[1], match[2], entries


def day(iso: str) -> str:
    value = date.fromisoformat(iso)
    return f"{value.day} {value:%B %Y}"


def stamp(iso: str) -> str:
    return f'<time datetime="{iso}">{day(iso)}</time>'


def entry(text: str) -> str:
    match = re.match(rf"({'|'.join(LABELS.values())}): (.*)", text, re.S)
    if match:
        kind = match[1].lower()
        return f'<li><strong class="{kind}">{match[1]}:</strong> {inline(match[2])}</li>'
    return f"<li>{inline(text)}</li>"


def changelog_group(name: str, title: str, source: str) -> str:
    """The releases of one component. The newest one is open."""
    parts = [f'<section class="app" id="{name}"><h2>{html.escape(title)}</h2>']
    newest = True
    for version, iso, entries in releases(source):
        if not iso and not entries:
            continue
        heading = f"<b>{version}</b> {stamp(iso)}" if iso else "<b>Not released yet</b>"
        count = f"{len(entries)} change{'' if len(entries) == 1 else 's'}"
        opened = " open" if iso and newest else ""
        newest = newest and not iso
        parts.append(
            f"<details{opened}><summary>{heading} <span>{count}</span></summary>"
            f"<ul>{''.join(map(entry, entries))}</ul></details>"
        )
    return "\n".join(parts) + "\n</section>"


def dependencies(folder: str) -> set[str]:
    """The Atode packages in the `dependencies` of a pubspec."""
    text = (ROOT / folder / "pubspec.yaml").read_text()
    block = re.search(r"^dependencies:\n((?:[ #].*\n|\n)*)", text, re.M)
    return set(re.findall(r"^  (atode_\w+):", block[1], re.M)) if block else set()


def shared_table() -> str:
    """Which app uses which shared package, from the pubspec files."""
    rows = []
    for package, use in SHARED.items():
        cells = []
        for folder in APPS.values():
            direct = dependencies(folder)
            every, queue = set(direct), list(direct)
            while queue:
                for name in dependencies(f"packages/{queue.pop()}") - every:
                    every.add(name)
                    queue.append(name)
            itself = folder == f"packages/{package}"
            kind = "direct" if package in direct or itself else "through" if package in every else ""
            words = {"direct": "Direct", "through": "Through another package", "": "No"}[kind]
            cells.append(f'<td><i class="{kind or "none"}"></i><span class="hide">{words}</span></td>')
        link = f"https://github.com/NakamaDevs/atode/tree/main/packages/{package}"
        rows.append(
            f'<tr><th scope="row"><a href="{link}">{package}</a><small>{use}</small></th>{"".join(cells)}</tr>'
        )
    head = "".join(f'<th scope="col">{app}</th>' for app in APPS)
    return (
        f'<table class="shared"><thead><tr><th scope="col">Package</th>{head}</tr></thead>'
        f"<tbody>{''.join(rows)}</tbody></table>"
    )


def values() -> dict[str, str]:
    """The text of each placeholder that comes from the repository."""
    components = tomllib.loads((ROOT / "releases.toml").read_text())["components"]
    groups, contents, found = [], [], {}
    for name, component in components.items():
        source = (ROOT / component["directory"] / "CHANGELOG.md").read_text()
        title = component["title"].removeprefix("Atode ")
        title = title[0].upper() + title[1:]
        version, iso = next((v, d) for v, d, _ in releases(source) if d)
        groups.append(changelog_group(name, title, source))
        contents.append(
            f'<li><a href="#{name}">{title}</a> <span>{version}, {stamp(iso)}</span></li>'
        )
        found[f"version:{name}"] = f'<a href="../changelog/#{name}">{version}, {day(iso)}</a>'
    return found | {
        "changelog": "\n".join(groups),
        "apps": "\n".join(contents),
        "shared": shared_table(),
    }


def fill(text: str, found: dict[str, str]) -> str:
    return re.sub(r"\{\{([\w:-]+)\}\}", lambda match: found[match[1]], text)


def build(out: Path) -> None:
    layout = (SITE / "_layout.html").read_text()
    found = values()
    for source in sorted(SITE.rglob("index.html")):
        name = source.relative_to(SITE)
        head, _, main = source.read_text().partition("\n\n")
        meta = dict(line.split(": ", 1) for line in head.splitlines())
        page = found | {
            "title": html.escape(meta["title"]),
            "description": html.escape(meta["description"]),
            "root": "../" * (len(name.parts) - 1),
        }
        for folder in ("docs", "platforms", "changelog"):
            page[f"current:{folder}"] = ' aria-current="page"' if name.parts[0] == folder else ""
        page["main"] = fill(main.strip(), page)
        target = out / name
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(fill(layout, page))


if __name__ == "__main__":
    build(Path(sys.argv[1]))
