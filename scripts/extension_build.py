"""Build, check, and zip the Atode Chrome extension.

    python scripts/extension_build.py build   # apps/chrome_extension/build/
    python scripts/extension_build.py build-dev  # build/extension-dev/ (GH-36)
    python scripts/extension_build.py check   # M3-AC11 checks on the build
    python scripts/extension_build.py zip     # build/atode-chrome-extension-<version>.zip
    python scripts/extension_build.py version # the pubspec version, for the tag check

The script uses only the standard library. `build` needs `dart` on PATH.
"""

from __future__ import annotations

import json
import os
import re
import shutil
import struct
import subprocess
import sys
import zipfile
from collections.abc import Callable
from html.parser import HTMLParser
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
APP = ROOT / "apps" / "chrome_extension"
# The development build reports errors to `sentry local` (GH-36). It goes to
# its own directory, so the release zip never holds it.
DEV_BUILD = ROOT / "build" / "extension-dev"
# A local build has its own name, title, and icons, so it differs from the
# Store install (GH-131). web/ holds the default ones. The GitHub ZIP and the
# Store ZIP get the default ones again.
DEV_SUFFIX = " Dev"
DEFAULT_ICONS = APP / "web" / "icons"
DEV_ICONS = APP / "icon" / "dev"
# Text that only the sentry local reporter puts in compiled code (GH36-AC7).
REPORTER_MARKERS = ("api/0/envelope", "atode@127.0.0.1")
# `identity` opens the sign-in window of the server (#53).
# `tabs` gives the address of each tab of the window (#109).
PERMISSIONS = {"storage", "alarms", "contextMenus", "tabs", "identity"}
# The shared web theme and the Inter files that it names (GH-65).
THEME_CSS = Path("packages") / "atode_web_theme" / "atode.css"
THEME_FONT_DIR = Path("packages") / "atode_theme" / "fonts"
THEME_FONTS = ("Inter-Regular.ttf", "Inter-Medium.ttf", "Inter-SemiBold.ttf", "OFL.txt")


def pubspec_version(pubspec: str) -> str:
    match = re.search(r"^version:\s*(\S+)\s*$", pubspec, re.MULTILINE)
    if not match:
        raise SystemExit("apps/chrome_extension/pubspec.yaml has no version.")
    return match.group(1)


class _PageScan(HTMLParser):
    """Collects inline scripts and the script files a page loads."""

    def __init__(self) -> None:
        super().__init__()
        self.inline: list[str] = []
        self.sources: list[str] = []
        self._in_script = False

    def handle_starttag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        for name, value in attrs:
            if name.startswith("on"):
                self.inline.append(f"<{tag} {name}=...>")
            if value and value.strip().lower().startswith("javascript:"):
                self.inline.append(f"<{tag} {name}=javascript:...>")
        if tag == "script":
            source = dict(attrs).get("src")
            if source:
                self.sources.append(source)
            else:
                self._in_script = True

    def handle_endtag(self, tag: str) -> None:
        if tag == "script":
            self._in_script = False

    def handle_data(self, data: str) -> None:
        if self._in_script and data.strip():
            self.inline.append("<script> with a body")


def _scan(html: str) -> _PageScan:
    scan = _PageScan()
    scan.feed(html)
    scan.close()
    return scan


def inline_scripts(html: str) -> list[str]:
    """Return a description of each inline script. The MV3 policy blocks them."""
    return _scan(html).inline


ICON_SIZES = (16, 32, 48, 128)


def png_info(data: bytes) -> tuple[int, int, int] | None:
    """Width, height, and color type of a PNG, or None when [data] is not one."""
    if len(data) < 33 or data[:8] != b"\x89PNG\r\n\x1a\n" or data[12:16] != b"IHDR":
        return None
    width, height = struct.unpack(">II", data[16:24])
    return width, height, data[25]


def contrast(first: str, second: str) -> float:
    """The WCAG 2 contrast ratio of two #RRGGBB colors (M6-AC5)."""

    def luminance(color: str) -> float:
        channels = [int(color[i : i + 2], 16) / 255 for i in (1, 3, 5)]
        r, g, b = (c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in channels)
        return 0.2126 * r + 0.7152 * g + 0.0722 * b

    light, dark = sorted((luminance(first), luminance(second)), reverse=True)
    return (light + 0.05) / (dark + 0.05)


def check_icons(build: Path, manifest: dict) -> list[str]:
    """Return the M6-AC4 problems of the icons that [manifest] names."""
    errors: list[str] = []
    wanted = sorted(str(size) for size in ICON_SIZES)
    places = {"icons": manifest.get("icons"), "action.default_icon": manifest.get("action", {}).get("default_icon")}
    for key, icons in places.items():
        if not isinstance(icons, dict) or sorted(icons) != wanted:
            errors.append(f"{key} must name exactly the sizes {', '.join(wanted)}.")
    files: set[tuple[str, str]] = set()
    for key, icons in places.items():
        if not isinstance(icons, dict):
            continue
        for size, name in icons.items():
            expected = f"icons/atode-{size}.png"
            if name != expected:
                errors.append(f"{key} names {name} for size {size}, not {expected}.")
            files.add((size, name))
    for size, name in sorted(files):
        path = build / name
        if not path.is_file():
            errors.append(f"The manifest names {name}, which is not in the build.")
            continue
        info = png_info(path.read_bytes())
        if info is None:
            errors.append(f"{name} is not a PNG.")
        elif size.isdigit() and info[:2] != (int(size), int(size)):
            errors.append(f"{name} is {info[0]}x{info[1]}, not {size}x{size}.")
    return errors


def icon_files(folder: Path) -> dict[str, bytes]:
    """The icon PNGs in [folder], by their path in a build."""
    return {f"icons/atode-{size}.png": (folder / f"atode-{size}.png").read_bytes() for size in ICON_SIZES}


def dev_manifest(manifest: dict) -> dict:
    """[manifest] with the name and the title of a local build (GH131-AC3)."""
    action = {**manifest["action"], "default_title": manifest["action"]["default_title"] + DEV_SUFFIX}
    return {**manifest, "name": manifest["name"] + DEV_SUFFIX, "action": action}


def manifest_bytes(manifest: dict) -> bytes:
    return (json.dumps(manifest, indent=2, ensure_ascii=False) + "\n").encode()


def write_dev_identity(build: Path) -> None:
    """Give [build] the dev name, title, and icons (GH131-AC3).

    The paths of the icons do not change, only their bytes.
    """
    path = build / "manifest.json"
    path.write_bytes(manifest_bytes(dev_manifest(json.loads(path.read_text(encoding="utf-8")))))
    for name, data in icon_files(DEV_ICONS).items():
        (build / name).write_bytes(data)


def release_manifest(manifest: dict) -> dict:
    """[manifest] of a local build with the default name and title (GH131-AC4b)."""
    action = manifest["action"]
    action = {**action, "default_title": action["default_title"].removesuffix(DEV_SUFFIX)}
    return {**manifest, "name": manifest["name"].removesuffix(DEV_SUFFIX), "action": action}


def release_entry(name: str, data: bytes) -> bytes:
    """The bytes that the GitHub ZIP holds for the file [name] of a local build."""
    if name == "manifest.json":
        return manifest_bytes(release_manifest(json.loads(data)))
    return icon_files(DEFAULT_ICONS).get(name, data)


def _identity_errors(files: dict[str, bytes], wanted: dict, icons: Path, look: str, criterion: str) -> list[str]:
    """The differences of [files] from the manifest [wanted] and the PNGs in [icons]."""
    manifest = json.loads(files["manifest.json"])
    errors: list[str] = []
    if manifest.get("key") != wanted["key"]:
        errors.append(f"The manifest key is not the key of web/manifest.json ({criterion}).")
    if manifest.get("name") != wanted["name"]:
        errors.append(f"name is {manifest.get('name')!r}, not {wanted['name']!r} ({criterion}).")
    title, wanted_title = manifest.get("action", {}).get("default_title"), wanted["action"]["default_title"]
    if title != wanted_title:
        errors.append(f"action.default_title is {title!r}, not {wanted_title!r} ({criterion}).")
    for name, data in icon_files(icons).items():
        if files.get(name) != data:
            errors.append(f"{name} is not the {look} icon ({criterion}).")
    return errors


def _web_manifest() -> dict:
    return json.loads((APP / "web" / "manifest.json").read_text(encoding="utf-8"))


def check_identity(build: Path) -> list[str]:
    """The problems of the dev identity of the local [build] (GH131-AC3)."""
    names = ["manifest.json", *icon_files(DEV_ICONS)]
    files = {name: (build / name).read_bytes() for name in names if (build / name).is_file()}
    return _identity_errors(files, dev_manifest(_web_manifest()), DEV_ICONS, "dev", "GH131-AC3")


def check_github_zip(archive: Path) -> list[str]:
    """The problems of the default identity of the GitHub ZIP [archive] (GH131-AC4b, AC5)."""
    with zipfile.ZipFile(archive) as zipped:
        files = {name: zipped.read(name) for name in zipped.namelist()}
    errors = _identity_errors(files, _web_manifest(), DEFAULT_ICONS, "default", "GH131-AC4b")
    return [f"{archive.name}: {error}" for error in errors]


def sentry_port(environment: dict[str, str]) -> int:
    """The `sentry local` port of a development build, from the environment."""
    raw = environment.get("ATODE_SENTRY_LOCAL_PORT", "8969")
    if not raw.isdigit() or not 1 <= int(raw) <= 65535:
        raise ValueError(f"ATODE_SENTRY_LOCAL_PORT must be from 1 to 65535, not {raw!r}.")
    return int(raw)


def compile_command(entry: Path, output: Path, sentry_port: int | None = None) -> list[str]:
    """The dart2js command of one entry point. A port makes a development build."""
    defines = (
        []
        if sentry_port is None
        else ["-DATODE_SENTRY_LOCAL=true", f"-DATODE_SENTRY_LOCAL_PORT={sentry_port}"]
    )
    return ["dart", "compile", "js", "-O2", *defines, "-o", str(output), str(entry)]


def hidden_permissions(build: Path, permissions: list[str]) -> list[str]:
    """The [permissions] with no static `chrome.<api>` call in a script of [build].

    The Chrome Web Store review reads the built JavaScript. It rejects a
    permission whose use it cannot find (GH123-AC2).
    """
    code = "\n".join(p.read_text(encoding="utf-8", errors="replace") for p in sorted(build.rglob("*.js")))
    return [p for p in permissions if not re.search(rf"\bchrome\.{re.escape(p)}(\.\w+)+\(", code)]


def check_build(build: Path, version: str, dev: bool = False) -> list[str]:
    """Return the M3-AC11, M5-AC8, and M6-AC4 problems of the build in [build]; empty means good."""
    manifest_file = build / "manifest.json"
    if not manifest_file.is_file():
        return [f"{manifest_file} does not exist. Run the build first."]
    errors: list[str] = []
    manifest = json.loads(manifest_file.read_text(encoding="utf-8"))
    if manifest.get("manifest_version") != 3:
        errors.append(f"manifest_version is {manifest.get('manifest_version')!r}, not 3.")
    if manifest.get("version") != version:
        errors.append(f"version is {manifest.get('version')!r}, the pubspec says {version!r}.")
    permissions = manifest.get("permissions", [])
    if sorted(permissions) != sorted(PERMISSIONS):
        errors.append(f"permissions are {permissions}, not exactly {sorted(PERMISSIONS)}.")
    for permission in hidden_permissions(build, permissions):
        errors.append(f"No built script has a static chrome.{permission} call (GH123-AC2).")
    for key in ("host_permissions", "optional_permissions", "optional_host_permissions"):
        if key in manifest:
            errors.append(f"{key} must not be set.")
    named = [
        manifest.get("background", {}).get("service_worker"),
        manifest.get("action", {}).get("default_popup"),
        manifest.get("options_ui", {}).get("page"),
    ]
    options = manifest.get("options_ui")
    if options is not None and options.get("open_in_tab") is not True:
        errors.append("options_ui must set open_in_tab to true (M5-AC8).")
    for name in filter(None, named):
        if not (build / name).is_file():
            errors.append(f"The manifest names {name}, which is not in the build.")
    errors.extend(check_icons(build, manifest))
    # GH65-AC7: the pages need the theme and Inter.
    for name in ["atode.css", *(f"fonts/{font}" for font in THEME_FONTS)]:
        if not (build / name).is_file():
            errors.append(f"{name} is not in the build (GH65-AC7).")
    for page in sorted(build.rglob("*.html")):
        scan = _scan(page.read_text(encoding="utf-8"))
        relative = page.relative_to(build)
        for found in scan.inline:
            errors.append(f"{relative} has an inline script: {found}")
        for source in scan.sources:
            if not (page.parent / source).is_file():
                errors.append(f"{relative} loads {source}, which is not in the build.")
    for leftover in sorted([*build.rglob("*.map"), *build.rglob("*.deps")]):
        errors.append(f"Compiler leftover in the build: {leftover.relative_to(build)}")
    if not dev:
        for script in sorted(build.rglob("*.js")):
            text = script.read_text(encoding="utf-8", errors="replace")
            if any(marker in text for marker in REPORTER_MARKERS):
                errors.append(
                    f"{script.relative_to(build)} holds the sentry local reporter (GH36-AC7)."
                )
    return errors


def write_zip(build: Path, archive: Path, entry: Callable[[str, bytes], bytes] | None = None) -> None:
    """Zip [build] with its files at the root. Same input, same bytes.

    [entry] gives the bytes of each file. The default is release_entry(), for
    the GitHub ZIP.
    """
    entry = entry or release_entry
    archive.parent.mkdir(parents=True, exist_ok=True)
    files = sorted(p for p in build.rglob("*") if p.is_file())
    with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED) as out:
        for path in files:
            name = path.relative_to(build).as_posix()
            info = zipfile.ZipInfo(name, _ZIP_TIME)
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = 0o644 << 16
            out.writestr(info, entry(name, path.read_bytes()))


_ZIP_TIME = (1980, 1, 1, 0, 0, 0)
_ENTRY_POINTS = ("background.dart", "options.dart", "popup.dart")


def copy_theme(build: Path, root: Path = ROOT) -> None:
    """Copy atode.css and the Inter files to [build] (GH65-AC7)."""
    shutil.copy2(root / THEME_CSS, build / "atode.css")
    (build / "fonts").mkdir(exist_ok=True)
    for name in THEME_FONTS:
        shutil.copy2(root / THEME_FONT_DIR / name, build / "fonts" / name)


def build_extension(app: Path = APP, build: Path | None = None, port: int | None = None) -> Path:
    """Compile the Dart entry points and copy the static web files.

    The build has the dev name, title, and icons (GH131-AC3).
    With [port], a development build for `sentry local` (GH36-AC6).
    """
    web = app / "web"
    build = build or app / "build"
    shutil.rmtree(build, ignore_errors=True)
    build.mkdir(parents=True)
    for path in sorted(web.iterdir()):
        if path.is_file() and path.suffix != ".dart":
            shutil.copy2(path, build / path.name)
        elif path.is_dir():
            shutil.copytree(path, build / path.name)
    write_dev_identity(build)
    copy_theme(build)
    for entry in _ENTRY_POINTS:
        output = build / f"{entry}.js"
        subprocess.run(compile_command(web / entry, output, port), cwd=app, check=True)
    for leftover in [*build.rglob("*.map"), *build.rglob("*.deps")]:
        leftover.unlink()
    return build


def main(argv: list[str]) -> int:
    if argv not in (["build"], ["build-dev"], ["check"], ["zip"], ["version"]):
        print("Usage: extension_build.py build|build-dev|check|zip|version", file=sys.stderr)
        return 2
    version = pubspec_version((APP / "pubspec.yaml").read_text(encoding="utf-8"))
    if argv == ["version"]:
        print(version)
        return 0
    if argv[0].startswith("build") and not (ROOT / ".dart_tool" / "package_config.json").is_file():
        # As scripts/dart-packages-check.sh: Dart would take the packages of
        # a parent folder, which is another checkout for a worktree.
        print(f"{ROOT} has no .dart_tool/package_config.json. Run: mise run dart:get", file=sys.stderr)
        return 1
    build = APP / "build"
    dev = argv == ["build-dev"]
    if argv == ["build"]:
        build = build_extension()
    elif dev:
        try:
            port = sentry_port(dict(os.environ))
        except ValueError as error:
            print(error, file=sys.stderr)
            return 1
        build = build_extension(build=DEV_BUILD, port=port)
    errors = check_build(build, version, dev=dev)
    if (build / "manifest.json").is_file():
        errors.extend(check_identity(build))
    for error in errors:
        print(error, file=sys.stderr)
    if errors:
        return 1
    if argv == ["zip"]:
        archive = ROOT / "build" / f"atode-chrome-extension-{version}.zip"
        write_zip(build, archive)
        errors = check_github_zip(archive)
        if errors:
            # Leave no ZIP that failed its check.
            archive.unlink()
            print(*errors, sep="\n", file=sys.stderr)
            return 1
        print(archive.relative_to(ROOT))
    else:
        print(f"{build.relative_to(ROOT)}: version {version}, checks passed.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
