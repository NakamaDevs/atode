"""Tests for scripts/extension_build.py. Run with `mise run scripts:test`."""

from __future__ import annotations

import contextlib
import io
import json
import tempfile
import unittest
import zipfile
from pathlib import Path

import extension_build as eb

MANIFEST = {
    "manifest_version": 3,
    "name": "Atode",
    "version": "0.1.0",
    "permissions": ["storage", "contextMenus", "activeTab"],
    "background": {"service_worker": "background.dart.js"},
    "action": {"default_popup": "index.html"},
}
PAGE = '<html><head><script src="popup.dart.js" defer></script></head><body></body></html>'


def make_build(root: Path, manifest: dict | None = None, page: str = PAGE) -> Path:
    build = root / "build"
    build.mkdir()
    (build / "manifest.json").write_text(json.dumps(manifest or MANIFEST))
    (build / "index.html").write_text(page)
    (build / "background.dart.js").write_text("//")
    (build / "popup.dart.js").write_text("//")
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

    def test_missing_build_fails(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            errors = eb.check_build(Path(tmp) / "nothing", "0.1.0")
        self.assertTrue(errors)


class WriteZipTest(unittest.TestCase):
    def test_m3_ac12_files_are_at_the_root_and_the_zip_is_repeatable(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            build = make_build(Path(tmp))
            (build / "icons").mkdir()
            (build / "icons" / "a.png").write_bytes(b"png")
            first, second = Path(tmp) / "a.zip", Path(tmp) / "b.zip"
            eb.write_zip(build, first)
            (build / "manifest.json").touch()
            eb.write_zip(build, second)
            with zipfile.ZipFile(first) as archive:
                names = archive.namelist()
            self.assertEqual(
                names,
                ["background.dart.js", "icons/a.png", "index.html", "manifest.json", "popup.dart.js"],
            )
            self.assertEqual(first.read_bytes(), second.read_bytes())


if __name__ == "__main__":
    unittest.main()
