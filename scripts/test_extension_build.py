"""Tests for scripts/extension_build.py. Run with `mise run scripts:test`."""

from __future__ import annotations

import contextlib
import hashlib
import io
import json
import shutil
import struct
import tempfile
import xml.etree.ElementTree as ET
import zlib
import unittest
import zipfile
from pathlib import Path
from unittest import mock

import extension_build as eb

ROOT = Path(__file__).resolve().parent.parent
APP = ROOT / "apps" / "chrome_extension"
SIZES = (16, 32, 48, 128)
ICONS = {str(size): f"icons/atode-{size}.png" for size in SIZES}
MANIFEST = {
    "manifest_version": 3,
    "name": "Atode",
    "version": "0.1.0",
    "permissions": ["storage", "alarms", "contextMenus", "tabs", "identity"],
    "background": {"service_worker": "background.dart.js"},
    "icons": ICONS,
    "action": {"default_title": "Atode", "default_popup": "index.html", "default_icon": ICONS},
}


def png(width: int, height: int, color_type: int = 6) -> bytes:
    """A small valid PNG of [width] x [height] pixels."""
    channels = {2: 3, 6: 4}[color_type]
    rows = b"".join(b"\x00" + bytes(width * channels) for _ in range(height))

    def chunk(kind: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    header = struct.pack(">IIBBBBB", width, height, 8, color_type, 0, 0, 0)
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b"")
# One static call for each permission of MANIFEST (#123).
WORKER = "".join(
    f"v.G.chrome.{call}(a);"
    for call in ("storage.local.get", "alarms.create", "contextMenus.create", "tabs.query", "identity.getRedirectURL")
)
PAGE = '<html><head><script src="popup.dart.js" defer></script></head><body></body></html>'


def make_build(root: Path, manifest: dict | None = None, page: str = PAGE) -> Path:
    build = root / "build"
    build.mkdir()
    (build / "manifest.json").write_text(json.dumps(manifest or MANIFEST))
    (build / "index.html").write_text(page)
    (build / "background.dart.js").write_text(WORKER)
    (build / "popup.dart.js").write_text("//")
    (build / "icons").mkdir()
    for size in SIZES:
        (build / "icons" / f"atode-{size}.png").write_bytes(png(size, size))
    # GH-65: the shared stylesheet and Inter.
    (build / "atode.css").write_text(":root {}")
    (build / "fonts").mkdir()
    for name in eb.THEME_FONTS:
        (build / "fonts" / name).write_bytes(name.encode())
    return build


class PubspecVersionTest(unittest.TestCase):
    def test_reads_the_version_line(self) -> None:
        self.assertEqual(eb.pubspec_version("name: x\nversion: 0.1.0\n"), "0.1.0")

    def test_missing_version_fails(self) -> None:
        with self.assertRaises(SystemExit):
            eb.pubspec_version("name: x\n")


class VersionCommandTest(unittest.TestCase):
    def test_prints_the_pubspec_version_for_the_tag_check(self) -> None:
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            status = eb.main(["version"])
        self.assertEqual(status, 0)
        self.assertEqual(out.getvalue().strip(), eb.pubspec_version((eb.APP / "pubspec.yaml").read_text()))


class InlineScriptsTest(unittest.TestCase):
    def test_external_script_is_fine(self) -> None:
        self.assertEqual(eb.inline_scripts(PAGE), [])

    def test_script_body_is_inline(self) -> None:
        self.assertEqual(len(eb.inline_scripts("<script>go()</script>")), 1)

    def test_event_handler_attribute_is_inline(self) -> None:
        self.assertEqual(len(eb.inline_scripts('<body onload="go()"></body>')), 1)

    def test_javascript_url_is_inline(self) -> None:
        self.assertEqual(len(eb.inline_scripts('<a href="javascript:go()">x</a>')), 1)


class CheckBuildTest(unittest.TestCase):
    def check(self, **kwargs) -> list[str]:
        with tempfile.TemporaryDirectory() as tmp:
            return eb.check_build(make_build(Path(tmp), **kwargs), "0.1.0")

    def test_m3_ac11_a_good_build_passes(self) -> None:
        self.assertEqual(self.check(), [])

    def test_m3_ac11_version_must_match_the_pubspec(self) -> None:
        errors = self.check(manifest={**MANIFEST, "version": "0.2.0"})
        self.assertTrue(any("version" in e for e in errors), errors)

    def test_m3_ac11_manifest_must_be_v3(self) -> None:
        errors = self.check(manifest={**MANIFEST, "manifest_version": 2})
        self.assertTrue(any("manifest_version" in e for e in errors), errors)

    def test_m3_ac11_permissions_must_be_exact(self) -> None:
        errors = self.check(manifest={**MANIFEST, "permissions": [*MANIFEST["permissions"], "tabs"]})
        self.assertTrue(any("permissions" in e for e in errors), errors)

    def test_m3_ac11_no_host_permissions(self) -> None:
        errors = self.check(manifest={**MANIFEST, "host_permissions": ["<all_urls>"]})
        self.assertTrue(any("host_permissions" in e for e in errors), errors)

    def test_m3_ac11_files_the_manifest_names_must_exist(self) -> None:
        manifest = {**MANIFEST, "background": {"service_worker": "missing.js"}}
        errors = self.check(manifest=manifest)
        self.assertTrue(any("missing.js" in e for e in errors), errors)

    def test_m3_ac11_scripts_a_page_loads_must_exist(self) -> None:
        errors = self.check(page='<script src="gone.js"></script>')
        self.assertTrue(any("gone.js" in e for e in errors), errors)

    def test_m3_ac11_no_inline_script(self) -> None:
        errors = self.check(page="<script>go()</script>")
        self.assertTrue(any("inline" in e for e in errors), errors)

    def test_m3_ac11_no_compiler_leftovers(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            build = make_build(Path(tmp))
            (build / "popup.dart.js.map").write_text("{}")
            (build / "popup.dart.js.deps").write_text("")
            errors = eb.check_build(build, "0.1.0")
        self.assertEqual(len([e for e in errors if "leftover" in e]), 2, errors)

    def test_m5_ac8_the_options_page_must_exist(self) -> None:
        manifest = {**MANIFEST, "options_ui": {"page": "options.html", "open_in_tab": True}}
        errors = self.check(manifest=manifest)
        self.assertTrue(any("options.html" in e for e in errors), errors)

    def test_m5_ac8_the_options_page_must_open_in_a_tab(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            manifest = {**MANIFEST, "options_ui": {"page": "index.html"}}
            errors = eb.check_build(make_build(Path(tmp), manifest=manifest), "0.1.0")
        self.assertTrue(any("open_in_tab" in e for e in errors), errors)

    def test_GH36_AC7_a_release_build_with_a_reporter_fails(self) -> None:
        for marker in ("/api/0/envelope/", "http://atode@127.0.0.1:8969/0"):
            with self.subTest(marker=marker), tempfile.TemporaryDirectory() as tmp:
                build = make_build(Path(tmp))
                (build / "background.dart.js").write_text(f"main();'{marker}'")
                errors = eb.check_build(build, "0.1.0")
                self.assertTrue(any("sentry local" in e for e in errors), errors)

    def test_GH36_AC7_a_dev_build_may_hold_the_reporter(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            build = make_build(Path(tmp))
            (build / "background.dart.js").write_text(f"{WORKER}'/api/0/envelope/'")
            self.assertEqual(eb.check_build(build, "0.1.0", dev=True), [])

    def test_GH123_AC2_each_permission_needs_a_static_call(self) -> None:
        for permission in MANIFEST["permissions"]:
            with self.subTest(permission), tempfile.TemporaryDirectory() as tmp:
                build = make_build(Path(tmp))
                # What dart2js wrote for a name made at run time.
                hidden = WORKER.replace(f"chrome.{permission}.", f'chrome["{permission}"].')
                (build / "background.dart.js").write_text(hidden)
                errors = eb.check_build(build, "0.1.0")
                self.assertEqual(len(errors), 1, errors)
                self.assertIn(f"chrome.{permission}", errors[0])

    def test_GH123_AC2_a_name_without_a_call_is_not_enough(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            build = make_build(Path(tmp))
            (build / "background.dart.js").write_text(WORKER.replace("alarms.create(a)", "alarms"))
            errors = eb.check_build(build, "0.1.0")
        self.assertTrue(any("chrome.alarms" in e for e in errors), errors)

    def test_GH123_AC1_any_script_of_the_build_can_hold_the_call(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            build = make_build(Path(tmp))
            (build / "background.dart.js").write_text("//")
            (build / "popup.dart.js").write_text(WORKER)
            self.assertEqual(eb.check_build(build, "0.1.0"), [])

    def test_missing_build_fails(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            errors = eb.check_build(Path(tmp) / "nothing", "0.1.0")
        self.assertTrue(errors)


class WriteZipTest(unittest.TestCase):
    def test_m3_ac12_files_are_at_the_root_and_the_zip_is_repeatable(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            build = make_build(Path(tmp))
            (build / "icons" / "a.png").write_bytes(b"png")
            first, second = Path(tmp) / "a.zip", Path(tmp) / "b.zip"
            eb.write_zip(build, first)
            (build / "manifest.json").touch()
            eb.write_zip(build, second)
            with zipfile.ZipFile(first) as archive:
                names = archive.namelist()
            self.assertEqual(
                names,
                [
                    "atode.css",
                    "background.dart.js",
                    "fonts/Inter-Medium.ttf",
                    "fonts/Inter-Regular.ttf",
                    "fonts/Inter-SemiBold.ttf",
                    "fonts/OFL.txt",
                    "icons/a.png",
                    "icons/atode-128.png",
                    "icons/atode-16.png",
                    "icons/atode-32.png",
                    "icons/atode-48.png",
                    "index.html",
                    "manifest.json",
                    "popup.dart.js",
                ],
            )
            self.assertEqual(first.read_bytes(), second.read_bytes())


class IconBuildTest(unittest.TestCase):
    def check(self, manifest: dict | None = None, change=None) -> list[str]:
        with tempfile.TemporaryDirectory() as tmp:
            build = make_build(Path(tmp), manifest)
            if change:
                change(build)
            return eb.check_build(build, "0.1.0")

    def test_m6_ac4_a_build_with_every_icon_passes(self) -> None:
        self.assertEqual(self.check(), [])

    def test_m6_ac4_icons_must_name_every_size(self) -> None:
        manifest = {**MANIFEST, "icons": {k: v for k, v in ICONS.items() if k != "48"}}
        self.assertTrue(any("icons" in e for e in self.check(manifest)))

    def test_m6_ac4_action_default_icon_must_name_every_size(self) -> None:
        manifest = {**MANIFEST, "action": {"default_popup": "index.html"}}
        self.assertTrue(any("default_icon" in e for e in self.check(manifest)))

    def test_m6_ac4_a_named_icon_must_exist(self) -> None:
        errors = self.check(change=lambda b: (b / "icons" / "atode-32.png").unlink())
        self.assertTrue(any("atode-32.png" in e for e in errors), errors)

    def test_m6_ac4_a_named_icon_must_have_its_size(self) -> None:
        errors = self.check(change=lambda b: (b / "icons" / "atode-16.png").write_bytes(png(32, 32)))
        self.assertTrue(any("atode-16.png" in e and "32x32" in e for e in errors), errors)

    def test_m6_ac4_a_named_icon_must_be_a_png(self) -> None:
        errors = self.check(change=lambda b: (b / "icons" / "atode-48.png").write_text("not a png"))
        self.assertTrue(any("atode-48.png" in e for e in errors), errors)

    def test_m6_ac4_a_bad_icons_entry_is_not_hidden_by_default_icon(self) -> None:
        manifest = {**MANIFEST, "icons": {**ICONS, "16": "icons/old-16.png"}}
        errors = self.check(manifest)
        self.assertTrue(any("old-16.png" in e for e in errors), errors)

    def test_m6_ac4_each_size_maps_to_its_atode_png(self) -> None:
        swapped = {**ICONS, "16": ICONS["32"], "32": ICONS["16"]}
        manifest = {**MANIFEST, "action": {"default_popup": "index.html", "default_icon": swapped}}
        errors = self.check(manifest)
        self.assertTrue(any("action.default_icon" in e and "icons/atode-16.png" in e for e in errors), errors)

    def test_m6_ac4_the_zip_holds_the_icons(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            build = make_build(Path(tmp))
            archive = Path(tmp) / "a.zip"
            eb.write_zip(build, archive)
            names = zipfile.ZipFile(archive).namelist()
        self.assertLessEqual(set(ICONS.values()), set(names))

    def test_m6_ac4_the_manifest_names_every_size(self) -> None:
        manifest = json.loads((APP / "web" / "manifest.json").read_text(encoding="utf-8"))
        self.assertEqual(manifest.get("icons"), ICONS)
        self.assertEqual(manifest["action"].get("default_icon"), ICONS)
        # The manifest carries the extension's own version, so a version bump
        # changes both files together (#17 moved it on to 0.6.1).
        pubspec = (APP / "pubspec.yaml").read_text(encoding="utf-8")
        version = next(
            line.split(":", 1)[1].strip()
            for line in pubspec.splitlines()
            if line.startswith("version:")
        )
        self.assertEqual(manifest["version"], version)
        self.assertEqual(version, "0.15.0")


class IconSourceTest(unittest.TestCase):
    svg = APP / "icon" / "atode.svg"
    dev_svg = APP / "icon" / "atode-dev.svg"

    def shapes(self, svg: Path | None = None) -> list[ET.Element]:
        root = ET.parse(svg or self.svg).getroot()
        return [e for e in root.iter() if e is not root and isinstance(e.tag, str)]

    def test_m6_ac1_the_svgs_are_the_only_sources_and_have_only_solid_shapes(self) -> None:
        sources = [p for p in APP.rglob("*.svg") if "build" not in p.relative_to(APP).parts]
        self.assertEqual(sorted(sources), sorted([self.svg, self.dev_svg]))
        for svg in (self.svg, self.dev_svg):
            self.assertEqual(ET.parse(svg).getroot().get("viewBox"), "0 0 128 128")
            for shape in self.shapes(svg):
                self.assertIn(shape.tag.split("}")[-1], {"rect", "path"})
                self.assertRegex(shape.get("fill", ""), r"^#[0-9A-Fa-f]{6}$")

    def test_m6_ac3_and_GH131_AC2_each_png_has_its_size_and_is_rgba(self) -> None:
        for folder in (APP / "web" / "icons", APP / "icon" / "dev"):
            for size in SIZES:
                path = folder / f"atode-{size}.png"
                with self.subTest(path=path):
                    self.assertEqual(eb.png_info(path.read_bytes()), (size, size, 6))

    def test_m6_ac3_and_GH131_AC2_the_recorded_hash_matches_each_svg(self) -> None:
        for svg in (self.svg, self.dev_svg):
            with self.subTest(svg=svg.name):
                recorded = Path(f"{svg}.sha256").read_text(encoding="utf-8").split()
                self.assertEqual(
                    recorded,
                    [hashlib.sha256(svg.read_bytes()).hexdigest(), svg.name],
                    "Run mise run icons:build.",
                )

    def test_GH131_AC1_the_dev_icon_is_the_ribbon_on_another_color_with_a_mark(self) -> None:
        tile, ribbon = self.shapes()
        dev_tile, dev_ribbon, *mark = self.shapes(self.dev_svg)
        self.assertEqual(dev_ribbon.attrib, ribbon.attrib)
        self.assertNotEqual(dev_tile.get("fill"), tile.get("fill"))
        self.assertEqual(len(mark), 1)
        self.assertGreaterEqual(eb.contrast(dev_ribbon.get("fill"), dev_tile.get("fill")), 3.0)
        self.assertGreaterEqual(eb.contrast(mark[0].get("fill"), dev_tile.get("fill")), 3.0)
        self.assertGreaterEqual(eb.contrast(dev_tile.get("fill"), "#FFFFFF"), 4.5)
        self.assertGreaterEqual(eb.contrast(dev_tile.get("fill"), "#35363A"), 2.0)

    def test_m6_ac5_the_icon_contrasts_on_light_and_dark_toolbars(self) -> None:
        shapes = self.shapes()
        self.assertEqual(sorted(shape.tag.split("}")[-1] for shape in shapes), ["path", "rect"])
        fills = {shape.tag.split("}")[-1]: shape.get("fill") for shape in shapes}
        tile, ribbon = fills["rect"], fills["path"]
        self.assertGreaterEqual(eb.contrast(ribbon, tile), 4.5)
        self.assertGreaterEqual(eb.contrast(tile, "#FFFFFF"), 4.5)
        self.assertGreaterEqual(eb.contrast(tile, "#35363A"), 2.0)
        self.assertGreaterEqual(eb.contrast(ribbon, "#35363A"), 10.0)

    def test_contrast_matches_the_wcag_formula(self) -> None:
        self.assertAlmostEqual(eb.contrast("#000000", "#FFFFFF"), 21.0)
        self.assertAlmostEqual(eb.contrast("#777777", "#777777"), 1.0)

    def test_png_info_refuses_other_data(self) -> None:
        self.assertIsNone(eb.png_info(b"GIF89a"))
        self.assertEqual(eb.png_info(png(3, 2, 2)), (3, 2, 2))


def icon_bytes(folder: Path) -> dict[str, bytes]:
    return {f"atode-{size}.png": (folder / f"atode-{size}.png").read_bytes() for size in SIZES}


class DevIdentityTest(unittest.TestCase):
    """GH131-AC3: each local build has the dev name, title, and icons."""

    def build(self, root: Path, port: int | None = None) -> Path:
        # The compiler has its own checks. Here only the static files matter.
        with mock.patch.object(eb.subprocess, "run"):
            return eb.build_extension(build=root / "build", port=port)

    def test_GH131_AC3_both_builds_have_the_dev_identity_and_the_key(self) -> None:
        source = json.loads((APP / "web" / "manifest.json").read_text(encoding="utf-8"))
        for port in (None, 8969):
            with self.subTest(port=port), tempfile.TemporaryDirectory() as tmp:
                build = self.build(Path(tmp), port)
                manifest = json.loads((build / "manifest.json").read_text(encoding="utf-8"))
                self.assertEqual(manifest["name"], "Atode Dev")
                self.assertEqual(manifest["action"]["default_title"], "Atode Dev")
                self.assertEqual(manifest["key"], source["key"])
                self.assertEqual(manifest["icons"], ICONS)
                self.assertEqual(icon_bytes(build / "icons"), icon_bytes(APP / "icon" / "dev"))
                self.assertEqual(eb.check_identity(build), [])

    def test_GH131_AC3_only_the_name_and_the_title_change_in_the_manifest(self) -> None:
        source = json.loads((APP / "web" / "manifest.json").read_text(encoding="utf-8"))
        self.assertEqual((source["name"], source["action"]["default_title"]), ("Atode", "Atode"))
        with tempfile.TemporaryDirectory() as tmp:
            manifest = json.loads((self.build(Path(tmp)) / "manifest.json").read_text(encoding="utf-8"))
        manifest["name"] = source["name"]
        manifest["action"]["default_title"] = source["action"]["default_title"]
        self.assertEqual(manifest, source)

    def test_GH131_AC2_the_two_icon_sets_differ_at_each_size(self) -> None:
        default, dev = icon_bytes(APP / "web" / "icons"), icon_bytes(APP / "icon" / "dev")
        for name in default:
            self.assertNotEqual(default[name], dev[name], name)

    def test_GH131_AC3_a_build_with_the_default_identity_fails_the_check(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            build = self.build(Path(tmp))
            (build / "manifest.json").write_bytes((APP / "web" / "manifest.json").read_bytes())
            (build / "icons" / "atode-16.png").write_bytes((APP / "web" / "icons" / "atode-16.png").read_bytes())
            errors = eb.check_identity(build)
        for text in ("name is 'Atode'", "default_title is 'Atode'", "icons/atode-16.png"):
            self.assertTrue(any(text in e for e in errors), (text, errors))
        self.assertEqual(len(errors), 3, errors)

    def test_GH131_AC3_a_build_without_the_key_fails_the_check(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            build = self.build(Path(tmp))
            manifest = json.loads((build / "manifest.json").read_text(encoding="utf-8"))
            del manifest["key"]
            (build / "manifest.json").write_text(json.dumps(manifest))
            errors = eb.check_identity(build)
        self.assertEqual(len(errors), 1, errors)
        self.assertIn("key", errors[0])


class GitHubZipTest(unittest.TestCase):
    """GH131-AC4b, AC5: the GitHub release ZIP has the default identity and the key."""

    def setUp(self) -> None:
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        with mock.patch.object(eb.subprocess, "run"):
            self.build = eb.build_extension(build=self.root / "build")
        self.archive = self.root / "github.zip"

    def files(self) -> dict[str, bytes]:
        with zipfile.ZipFile(self.archive) as archive:
            return {name: archive.read(name) for name in archive.namelist()}

    def rewrite(self, changes: dict[str, bytes]) -> list[str]:
        files = {**self.files(), **changes}
        with zipfile.ZipFile(self.archive, "w") as archive:
            for name, data in files.items():
                archive.writestr(name, data)
        return eb.check_github_zip(self.archive)

    def test_GH131_AC4b_the_manifest_is_the_default_one_with_the_key(self) -> None:
        eb.write_zip(self.build, self.archive)
        manifest = json.loads(self.files()["manifest.json"])
        self.assertEqual(manifest, json.loads((APP / "web" / "manifest.json").read_text(encoding="utf-8")))
        self.assertEqual((manifest["name"], manifest["action"]["default_title"]), ("Atode", "Atode"))
        self.assertIn("key", manifest)

    def test_GH131_AC4b_the_icons_are_the_default_ones_byte_for_byte(self) -> None:
        eb.write_zip(self.build, self.archive)
        files = self.files()
        for name, data in icon_bytes(APP / "web" / "icons").items():
            self.assertEqual(files[f"icons/{name}"], data, name)
        self.assertEqual(eb.check_github_zip(self.archive), [])

    def test_GH131_AC4b_the_local_build_keeps_the_dev_identity(self) -> None:
        eb.write_zip(self.build, self.archive)
        self.assertEqual(eb.check_identity(self.build), [])

    def test_GH131_AC5_a_dev_manifest_fails_the_check(self) -> None:
        eb.write_zip(self.build, self.archive)
        errors = self.rewrite({"manifest.json": (self.build / "manifest.json").read_bytes()})
        self.assertEqual(len(errors), 2, errors)
        self.assertIn("name is 'Atode Dev'", errors[0])
        self.assertIn("default_title is 'Atode Dev'", errors[1])

    def test_GH131_AC5_a_dev_icon_fails_the_check_at_each_size(self) -> None:
        for name, data in icon_bytes(APP / "icon" / "dev").items():
            with self.subTest(name=name):
                eb.write_zip(self.build, self.archive)
                errors = self.rewrite({f"icons/{name}": data})
                self.assertEqual(len(errors), 1, errors)
                self.assertIn(f"icons/{name} is not the default icon", errors[0])

    def test_GH131_AC4b_a_zip_without_the_key_fails_the_check(self) -> None:
        eb.write_zip(self.build, self.archive)
        manifest = json.loads(self.files()["manifest.json"])
        del manifest["key"]
        errors = self.rewrite({"manifest.json": json.dumps(manifest).encode()})
        self.assertEqual(len(errors), 1, errors)
        self.assertIn("key", errors[0])

    def test_GH131_AC5_the_zip_step_fails_and_leaves_no_zip(self) -> None:
        version = eb.pubspec_version((APP / "pubspec.yaml").read_text(encoding="utf-8"))
        app = self.root / "app"
        shutil.copytree(APP / "web", app / "web")
        shutil.copytree(APP / "icon", app / "icon")
        shutil.copy2(APP / "pubspec.yaml", app / "pubspec.yaml")
        shutil.copytree(self.build, app / "build")
        archive = self.root / "build" / f"atode-chrome-extension-{version}.zip"
        err, out = io.StringIO(), io.StringIO()
        with (
            mock.patch.object(eb, "APP", app),
            mock.patch.object(eb, "ROOT", self.root),
            mock.patch.object(eb, "check_build", return_value=[]),
            contextlib.redirect_stderr(err),
            contextlib.redirect_stdout(out),
        ):
            self.assertEqual(eb.main(["zip"]), 0, err.getvalue())
            self.assertTrue(archive.is_file())
            with mock.patch.object(eb, "release_entry", lambda name, data: data):
                self.assertEqual(eb.main(["zip"]), 1)
        self.assertIn("name is 'Atode Dev'", err.getvalue())
        self.assertIn("icons/atode-16.png is not the default icon", err.getvalue())
        self.assertFalse(archive.exists())


class DevBuildTest(unittest.TestCase):
    def test_GH36_AC6_the_release_compile_has_no_define(self) -> None:
        command = eb.compile_command(Path("in.dart"), Path("out.js"))
        self.assertEqual(command, ["dart", "compile", "js", "-O2", "-o", "out.js", "in.dart"])

    def test_GH36_AC6_the_dev_compile_passes_the_defines(self) -> None:
        command = eb.compile_command(Path("in.dart"), Path("out.js"), sentry_port=9100)
        self.assertIn("-DATODE_SENTRY_LOCAL=true", command)
        self.assertIn("-DATODE_SENTRY_LOCAL_PORT=9100", command)

    def test_GH36_AC6_the_dev_build_goes_to_its_own_directory(self) -> None:
        self.assertEqual(eb.DEV_BUILD, eb.ROOT / "build" / "extension-dev")
        self.assertNotEqual(eb.DEV_BUILD, eb.APP / "build")

    def test_GH36_AC6_the_dev_port_comes_from_the_environment(self) -> None:
        self.assertEqual(eb.sentry_port({}), 8969)
        self.assertEqual(eb.sentry_port({"ATODE_SENTRY_LOCAL_PORT": "9100"}), 9100)
        for bad in ("0", "70000", "x"):
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                eb.sentry_port({"ATODE_SENTRY_LOCAL_PORT": bad})


class ThemeTest(unittest.TestCase):
    """GH65-AC7: the extension pages use the shared stylesheet and Inter."""

    def test_GH65_AC7_copy_theme_copies_the_stylesheet_and_three_fonts(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root, build = Path(tmp) / "root", Path(tmp) / "build"
            theme = root / "packages" / "atode_web_theme"
            fonts = root / "packages" / "atode_theme" / "fonts"
            theme.mkdir(parents=True)
            fonts.mkdir(parents=True)
            build.mkdir()
            (theme / "atode.css").write_text(":root {}")
            for name in [*eb.THEME_FONTS, "Inter-Bold.ttf"]:
                (fonts / name).write_bytes(name.encode())
            eb.copy_theme(build, root)
            self.assertEqual((build / "atode.css").read_text(), ":root {}")
            self.assertEqual(sorted(p.name for p in (build / "fonts").iterdir()), sorted(eb.THEME_FONTS))
            for name in eb.THEME_FONTS:
                self.assertEqual((build / "fonts" / name).read_bytes(), (fonts / name).read_bytes())

    def test_GH65_AC7_the_real_theme_files_are_there(self) -> None:
        self.assertTrue((ROOT / "packages" / "atode_web_theme" / "atode.css").is_file())
        for name in eb.THEME_FONTS:
            self.assertTrue((ROOT / "packages" / "atode_theme" / "fonts" / name).is_file(), name)

    def test_GH65_AC7_a_build_without_the_theme_fails(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            build = make_build(Path(tmp))
            (build / "fonts" / "Inter-Regular.ttf").unlink()
            (build / "atode.css").unlink()
            errors = eb.check_build(build, "0.1.0")
        self.assertTrue(any("atode.css" in e for e in errors), errors)
        self.assertTrue(any("Inter-Regular.ttf" in e for e in errors), errors)

    def test_GH65_AC7_GH77_AC44_and_GH109_AC11_the_permissions_are_exact(self) -> None:
        self.assertEqual(
            eb.PERMISSIONS,
            {"storage", "alarms", "contextMenus", "tabs", "identity"},
        )
        manifest = json.loads((APP / "web" / "manifest.json").read_text())
        self.assertEqual(sorted(manifest["permissions"]), sorted(eb.PERMISSIONS))
        self.assertNotIn("host_permissions", manifest)
        self.assertNotIn("content_security_policy", manifest)
        self.assertNotIn("web_accessible_resources", manifest)

class PackagesTest(unittest.TestCase):
    def test_a_worktree_with_no_resolved_packages_is_refused(self) -> None:
        for command in ("build", "build-dev"):
            with self.subTest(command), tempfile.TemporaryDirectory() as folder:
                errors = io.StringIO()
                with (
                    mock.patch.object(eb, "ROOT", Path(folder)),
                    mock.patch.object(eb, "build_extension") as build,
                    contextlib.redirect_stderr(errors),
                ):
                    self.assertEqual(eb.main([command]), 1)
                build.assert_not_called()
                self.assertIn("mise run dart:get", errors.getvalue())


if __name__ == "__main__":
    unittest.main()
