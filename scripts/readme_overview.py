"""Write the generated blocks of README.md (issue #46).

    python scripts/readme_overview.py           write the blocks
    python scripts/readme_overview.py --check   fail when a block is not current

README.md holds three blocks, each between two marker comments:

    screenshots    images from docs/screenshots/, with the versions that the
                   "Made from" block of docs/screenshots/README.md names
    architecture   one section for each level of the Celesketch map in
                   docs/architecture/celesketch-map.json: the image, a
                   Mermaid flowchart with every name, and one line for each
                   component from docs/architecture/components.toml
    stack          the exact versions, read from mise.toml, pubspec.lock,
                   the extension manifest, and the deploy files

The script uses only the standard library.
"""

from __future__ import annotations

import json
import re
import sys
import tomllib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MAP = "docs/architecture/celesketch-map.json"
COMPONENTS = "docs/architecture/components.toml"
GALLERY = "docs/screenshots"
LEVEL_IMAGES = "docs/images/architecture"
# The browser-console script that pinned the labels in the level images (#52).
PIN_SCRIPT = "scripts/celesketch-pin-labels.js"
BLOCKS = ("screenshots", "architecture", "stack")


class OverviewError(Exception):
    """An input that the generator cannot use. The message says what to fix."""


# --- the map --------------------------------------------------------------


def node_id(slug: str) -> str:
    return re.sub(r"[^A-Za-z0-9]", "_", slug)


def label(text: str) -> str:
    """A Mermaid label in quotes. Mermaid reads #quot; as a quote mark."""
    return '"' + text.replace('"', "#quot;") + '"'


class Map:
    def __init__(self, document: dict) -> None:
        self.components = document["components"]
        self.connections = document["connections"]
        self.by_id = {c["id"]: c for c in self.components}

    def top(self, component: dict) -> dict:
        while component["parent"] is not None:
            component = self.by_id[component["parent"]]
        return component

    def top_level(self) -> list[dict]:
        return [c for c in self.components if c["parent"] is None]

    def children(self, parent: dict) -> list[dict]:
        return [c for c in self.components if c["parent"] == parent["id"]]

    def levels(self) -> list[dict]:
        """The top-level components that have children, in map order."""
        return [c for c in self.top_level() if self.children(c)]

    def ends(self, connection: dict) -> tuple[dict, dict]:
        return self.by_id[connection["from"]["componentId"]], self.by_id[connection["to"]["componentId"]]


def _edge(source: dict, target: dict, connection: dict) -> str:
    arrow = "<-->" if connection.get("direction") == "both" else "-->"
    return f"    {node_id(source['slug'])} {arrow}|{label(connection['name'])}| {node_id(target['slug'])}"


def overview_flowchart(atlas: Map) -> str:
    """GH46-AC13. Each connection between two top-level components, or
    between their parts, shows between the two top-level components."""
    lines = ["flowchart LR"]
    lines += [f"    {node_id(c['slug'])}[{label(c['name'])}]" for c in atlas.top_level()]
    seen: set[str] = set()
    for connection in atlas.connections:
        source, target = (atlas.top(end) for end in atlas.ends(connection))
        if source is target:
            continue
        edge = _edge(source, target, connection)
        if edge not in seen:
            seen.add(edge)
            lines.append(edge)
    return "\n".join(lines)


def level_flowchart(atlas: Map, level: dict) -> str:
    """GH46-AC12. The children of [level] in one subgraph, and each component
    outside it that a connection reaches."""
    inside = atlas.children(level)
    inside_ids = {c["id"] for c in inside}
    edges: list[str] = []
    outside: list[dict] = []
    for connection in atlas.connections:
        source, target = atlas.ends(connection)
        if source["id"] not in inside_ids and target["id"] not in inside_ids:
            continue
        for end in (source, target):
            if end["id"] not in inside_ids and end not in outside:
                outside.append(end)
        edges.append(_edge(source, target, connection))
    lines = ["flowchart LR", f"    subgraph {node_id(level['slug'])}[{label(level['name'])}]"]
    lines += [f"        {node_id(c['slug'])}[{label(c['name'])}]" for c in inside]
    lines.append("    end")
    for component in outside:
        name = component["name"]
        if component["parent"] is not None:
            name = f"{name} ({atlas.top(component)['name']})"
        lines.append(f"    {node_id(component['slug'])}[{label(name)}]")
    return "\n".join(lines + edges)


# --- the architecture block -------------------------------------------------


def load_entries(root: Path, atlas: Map) -> dict:
    """GH46-AC14. components.toml, checked against the map and the files."""
    data = tomllib.loads((root / COMPONENTS).read_text(encoding="utf-8"))
    entries = data.get("components", {})
    slugs = [c["slug"] for c in atlas.components]
    errors = [f"{COMPONENTS} has no entry for the map component `{slug}`." for slug in slugs if slug not in entries]
    errors += [f"{COMPONENTS} has the entry `{slug}`, which is not in the map." for slug in entries if slug not in slugs]
    for slug, entry in entries.items():
        for key in ("file", "what"):
            if not entry.get(key):
                errors.append(f"{COMPONENTS}: `{slug}` has no `{key}`.")
        if entry.get("file") and not (root / entry["file"]).exists():
            errors.append(f"{COMPONENTS}: the file of `{slug}` does not exist: {entry['file']}.")
    level_slugs = ["overview"] + [c["slug"] for c in atlas.levels()]
    errors += [f"{COMPONENTS}: the gaps name `{slug}`, which is not a level." for slug in data.get("gaps", {}) if slug not in level_slugs]
    if errors:
        raise OverviewError("\n".join(errors))
    return data


def _component_lines(components: list[dict], entries: dict) -> list[str]:
    return [f"- **{c['name']}** (`{entries[c['slug']]['file']}`): {entries[c['slug']]['what']}." for c in components]


def _gap_lines(gaps: list[str]) -> list[str]:
    if not gaps:
        return []
    return ["", "The code has more than the map shows:", "", *[f"- {gap}" for gap in gaps]]


def architecture_block(root: Path) -> str:
    atlas = Map(json.loads((root / MAP).read_text(encoding="utf-8"))["document"])
    data = load_entries(root, atlas)
    entries, gaps, source = data["components"], data.get("gaps", {}), data["map"]
    page = source["page"]
    out = [
        f"[![The Atode architecture map](docs/images/architecture-map.png)]({page})",
        "",
        f"Select the image to open the [3D map]({page}) in Celesketch. The viewer shows the",
        "name of a part only when the pointer is on it. So each level below has an",
        "image of the map with every name, and a flowchart.",
        "",
        f"The level images are captures of the viewer. [`{PIN_SCRIPT}`]({PIN_SCRIPT}) moved the",
        "pointer across each level and pinned every label. Celesketch has no label for an",
        "exit to another level. We added those labels; each has the line \"Link to the top level\".",
        "",
        f"The flowcharts come from `{MAP}`, revision {source['revision']} of the map,",
        f"fetched on {source['fetched']}. `mise run readme:overview` writes them again. The",
        "level images are captures from 2026-12-10. They do not change when the map changes.",
        "[docs/architecture.md](docs/architecture.md) has sequence diagrams for a save,",
        "a sync, and a sign-in.",
        "",
        "### Overview",
        "",
        "```mermaid",
        overview_flowchart(atlas),
        "```",
        "",
        *_component_lines(atlas.top_level(), entries),
        *_gap_lines(gaps.get("overview", [])),
    ]
    for level in atlas.levels():
        image = f"{LEVEL_IMAGES}/level-{level['slug']}.jpg"
        if not (root / image).is_file():
            raise OverviewError(f"The level `{level['slug']}` has no image: {image}.")
        out += [
            "",
            f"### {level['name']}",
            "",
            f"![The {level['name']} level of the map]({image})",
            *([""] + [data["image_notes"][level["slug"]]] if level["slug"] in data.get("image_notes", {}) else []),
            "",
            "```mermaid",
            level_flowchart(atlas, level),
            "```",
            "",
            *_component_lines(atlas.children(level), entries),
            *_gap_lines(gaps.get(level["slug"], [])),
        ]
    return "\n".join(out)


# --- the stack block --------------------------------------------------------


def _find(root: Path, path: str, pattern: str, what: str) -> str:
    """The first group of [pattern] in the file. GH46-AC15: a source that
    cannot be read is an error."""
    file = root / path
    if not file.is_file():
        raise OverviewError(f"The stack block reads {what} from {path}, which does not exist.")
    match = re.search(pattern, file.read_text(encoding="utf-8"), re.MULTILINE)
    if not match:
        raise OverviewError(f"The stack block cannot find {what} in {path}.")
    return match.group(1)


def _locked(root: Path, package: str) -> str:
    return _find(root, "pubspec.lock", rf'^  {re.escape(package)}:\n(?:    .*\n)*?    version: "([^"]+)"', f"the version of {package}")


def _tools(root: Path) -> dict:
    return tomllib.loads((root / "mise.toml").read_text(encoding="utf-8")).get("tools", {})


def _dev_stack_rows(root: Path) -> list[tuple[str, str, str, str]]:
    """The Aspire CLI and Node, which only the local development stack uses
    (#35). A row shows only when mise.toml pins the tool."""
    tools = _tools(root)
    names = [("aspire", "Aspire CLI"), ("node", "Node.js, for the TypeScript AppHost of Aspire")]
    return [
        ("Local development stack", technology, tools[tool], "`mise.toml`")
        for tool, technology in names
        if isinstance(tools.get(tool), str)
    ]


def _debugging_rows(root: Path) -> list[tuple[str, str, str, str]]:
    """The Sentry CLI of `mise run sentry-local` (#36), when mise.toml pins it."""
    versions = [v for k, v in _tools(root).items() if k.startswith("github:getsentry/toolkit[") and isinstance(v, str)]
    return [("Local debugging", "Sentry CLI, for `sentry local`", v, "`mise.toml`") for v in versions]


def _dart_sdk(root: Path) -> str:
    """The version of the `http:dart[...]` tool in mise.toml."""
    tools = _tools(root)
    versions = [version for name, version in tools.items() if name.startswith("http:dart[")]
    if len(versions) != 1 or not isinstance(versions[0], str):
        raise OverviewError("The stack block cannot find the Dart SDK version in mise.toml.")
    return versions[0]


def _short_digest(image: str) -> str:
    """`name@sha256:<first 12>`, enough to compare with the source file."""
    name, _, digest = image.partition("@sha256:")
    return f"{name}@sha256:{digest[:12]}" if digest else name


def stack_rows(root: Path) -> list[tuple[str, str, str, str]]:
    dart = _dart_sdk(root)
    manifest_path = "apps/chrome_extension/web/manifest.json"
    manifest = json.loads((root / manifest_path).read_text(encoding="utf-8"))
    production_postgres = _find(root, "deploy/compose.yaml", r"^\s*image:\s*(\S*postgres\S*)", "the Postgres image")
    local_postgres = _find(root, "scripts/server-db-up.sh", r"^image=(\S+)", "the local Postgres image")
    base = _find(root, "deploy/Dockerfile", r"^FROM (\S+)\s*$", "the base image of the server")
    return [
        ("All code", "Dart SDK", dart, "`mise.toml`"),
        ("Chrome extension", "Chrome Manifest", f"V{manifest['manifest_version']}, Chrome {manifest['minimum_chrome_version']} or later", f"`{manifest_path}`"),
        ("Chrome extension and web app", "[Jaspr](https://pub.dev/packages/jaspr), compiled with dart2js", _locked(root, "jaspr"), "`pubspec.lock`"),
        ("Server", "[Serverpod](https://pub.dev/packages/serverpod)", _locked(root, "serverpod"), "`pubspec.lock`"),
        ("Clients", "[serverpod_client](https://pub.dev/packages/serverpod_client)", _locked(root, "serverpod_client"), "`pubspec.lock`"),
        ("Database, deployed", "Postgres image", f"`{_short_digest(production_postgres)}`", "`deploy/compose.yaml`"),
        ("Database, local and tests", "Postgres image", f"`{_short_digest(local_postgres)}`", "`scripts/server-db-up.sh`"),
        ("Server image", "Base image", f"`{_short_digest(base)}`", "`deploy/Dockerfile`"),
        ("E2E checks", "[puppeteer](https://pub.dev/packages/puppeteer) with the local Google Chrome", _locked(root, "puppeteer"), "`pubspec.lock`"),
        *_dev_stack_rows(root),
        *_debugging_rows(root),
    ]


def stack_block(root: Path) -> str:
    node = any(technology.startswith("Node.js") for _, technology, _, _ in stack_rows(root))
    out = [
        "Everything that ships is Dart. `mise run readme:overview` reads each version from the",
        "file in the last column, and `mise run verify` fails when this table is not",
        "current.",
        "",
        "| Part | Technology | Version | Source |",
        "|---|---|---|---|",
        *[f"| {part} | {technology} | {version} | {source} |" for part, technology, version, source in stack_rows(root)],
        "",
        "An image that is pinned by digest shows the first 12 characters of the digest.",
        "The deployed Postgres image has no version tag in the repository. The",
        "extension calls `chrome.*` through its own `dart:js_interop` bindings, not",
        "through the `chrome_extension` package. Flutter is not in the repository:",
        "the Flutter apps are planned.",
        (
            "Node is a tool of the local development stack only ([#35](https://github.com/NakamaDevs/atode/issues/35)). No part that ships uses it."
            if node
            else "Node is not in the repository. It comes only if Aspire lands ([#35](https://github.com/NakamaDevs/atode/issues/35))."
        ),
    ]
    return "\n".join(out)


# --- the screenshots block --------------------------------------------------

# The components that the "Made from" block of the gallery page names.
GALLERY_COMPONENTS = ("Chrome extension", "Web app", "Admin app", "Server", "Desktop app", "Mobile app")

# The states of a component in the "Made from" block, besides "released" (GH-90).
GALLERY_STATES = ("with changes after the release", "not released yet")

# The images that the README shows: the file and the component that the
# caption names. Each surface is here (GH66-AC6), and three of them have a
# light and a dark image.
SHOWN = [
    ("extension-popup-links.png", "Chrome extension", "The popup of the Chrome extension, with saved links"),
    ("extension-popup-links-dark.png", "Chrome extension", "The popup of the Chrome extension, in the dark color scheme"),
    ("web-signed-in-light.png", "Web app", "The web app, with the devices and the saved links of an account"),
    ("admin-accounts-dark.png", "Admin app", "The admin site in the dark color scheme, with synthetic accounts"),
    ("desktop-details-light.png", "Desktop app", "The desktop app on macOS, with a search and the details of a link"),
    ("desktop-links-dark.png", "Desktop app", "The desktop app in the dark color scheme, with saved links"),
    ("mobile-links-light.png", "Mobile app", "The mobile app for iOS and Android, with saved links"),
    ("mobile-sync-connected-dark.png", "Mobile app", "The sync screen of the mobile app, in the dark color scheme"),
]


def gallery_versions(root: Path) -> dict[str, str]:
    """GH46-AC17, GH66-AC5. The versions in the "Made from" block of the gallery page."""
    page = root / GALLERY / "README.md"
    if not page.is_file():
        raise OverviewError(f"{GALLERY}/README.md does not exist. Run `mise run screenshots`.")
    text = page.read_text(encoding="utf-8")
    versions = {}
    for name in GALLERY_COMPONENTS:
        # GH90-AC5: "- <name> <version>, <state>"; an older page has no state.
        match = re.search(rf"^- {name} (\S+?)(?:, (.+))?$", text, re.MULTILINE)
        if not match:
            raise OverviewError(f"{GALLERY}/README.md does not name the version of: {name}.")
        version, state = match.group(1), match.group(2)
        if state is None or state == "released":
            versions[name] = version
        elif state in GALLERY_STATES:
            versions[name] = f"{version} ({state})"
        else:
            raise OverviewError(f"{GALLERY}/README.md gives {name} the state {state!r}, which is not one of {GALLERY_STATES}.")
    return versions


def screenshots_block(root: Path) -> str:
    versions = gallery_versions(root)
    out = [
        f"These images show the Chrome extension {versions['Chrome extension']}, the web app {versions['Web app']}, the",
        f"admin app {versions['Admin app']}, the desktop app {versions['Desktop app']}, and the mobile app {versions['Mobile app']},",
        f"with the server {versions['Server']}. A script makes them from synthetic data: the",
        "accounts, the links, and the tokens are not real. Headless Chrome makes",
        "the browser images. Widget tests draw the desktop and mobile images from",
        "the code of the apps, so they have no window frame and no status bar.",
        f"[The gallery]({GALLERY}/README.md) has every screen and state, in the",
        "light and the dark color scheme.",
    ]
    for file, component, caption in SHOWN:
        if not (root / GALLERY / file).is_file():
            raise OverviewError(f"{GALLERY}/{file} does not exist. Run `mise run screenshots`.")
        out += ["", f"![{caption}]({GALLERY}/{file})", "", f"{caption}. {component} {versions[component]}."]
    return "\n".join(out)


# --- README.md ---------------------------------------------------------------


def markers(name: str) -> tuple[str, str]:
    return f"<!-- generated:{name}:start -->", f"<!-- generated:{name}:end -->"


def replace_block(text: str, name: str, body: str) -> str:
    start, end = markers(name)
    if text.count(start) != 1 or text.count(end) != 1 or text.index(start) > text.index(end):
        raise OverviewError(f"README.md needs one `{start}` line and one `{end}` line after it.")
    head, rest = text.split(start, 1)
    return f"{head}{start}\n{body}\n{end}{rest.split(end, 1)[1]}"


def render(root: Path, readme: str) -> str:
    builders = {"screenshots": screenshots_block, "architecture": architecture_block, "stack": stack_block}
    for name in BLOCKS:
        readme = replace_block(readme, name, builders[name](root))
    return readme


def main(argv: list[str]) -> int:
    readme = ROOT / "README.md"
    try:
        current = readme.read_text(encoding="utf-8")
        wanted = render(ROOT, current)
    except OverviewError as error:
        print(f"readme_overview.py: {error}", file=sys.stderr)
        return 1
    if "--check" in argv:
        if wanted != current:
            print("README.md is not current. Run `mise run readme:overview` and commit the result.", file=sys.stderr)
            return 1
        return 0
    readme.write_text(wanted, encoding="utf-8")
    print("Wrote the generated blocks of README.md.")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
