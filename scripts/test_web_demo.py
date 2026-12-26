"""Tests for scripts/web_demo.py, the demo bundle of the web app (GH-147).

A fake `dart` on PATH writes main.dart.js, so the tests need no Dart SDK.
"""

from __future__ import annotations

import hashlib
import os
import re
import shutil
import stat
import subprocess
import sys
import tempfile
import tomllib
import unittest
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "scripts"))

from test_web_build import FAKE_DART, THEME_FONTS, clean_environment  # noqa: E402

SCRIPTS = ["web_demo.py", "extension_build.py", "extension_store.py", "web-theme-copy.sh", "dart-packages-check.sh"]
COPIED = [
    "apps/web/demo/index.html",
    "apps/web/demo/main.dart",
    "apps/web/demo/demo.css",
    "apps/web/web/styles.css",
    "apps/web/pubspec.yaml",
    "packages/atode_web_theme/atode.css",
]


class WebDemoTest(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.tmp)
        self.repo = self.tmp / "repo"
        for name in [*COPIED, *(f"scripts/{s}" for s in SCRIPTS), *(f"packages/atode_theme/fonts/{f}" for f in THEME_FONTS)]:
            target = self.repo / name
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy(ROOT / name, target)
        packages = self.repo / ".dart_tool" / "package_config.json"
        packages.parent.mkdir()
        packages.write_text("{}\n")
        bin_dir = self.tmp / "bin"
        bin_dir.mkdir()
        dart = bin_dir / "dart"
        dart.write_text(FAKE_DART)
        dart.chmod(dart.stat().st_mode | stat.S_IEXEC)
        home = self.tmp / "home"
        home.mkdir()
        self.log = self.tmp / "dart.log"
        self.env = clean_environment(home, bin_dir) | {"FAKE_LOG": str(self.log), "PYTHONDONTWRITEBYTECODE": "1"}
        subprocess.run(["git", "init", "-q", str(self.repo)], check=True, env=self.env)
        self.out = self.repo / "build" / "web-demo"
        self.version = re.search(r"^version: (\S+)$", (ROOT / "apps/web/pubspec.yaml").read_text(), re.M).group(1)
        self.zip = self.out / f"atode-web-demo-{self.version}.zip"

    def build(self, **extra: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [sys.executable, "scripts/web_demo.py"],
            cwd=self.repo,
            env=self.env | extra,
            capture_output=True,
            text=True,
        )

    def edit(self, name: str, old: str, new: str) -> None:
        path = self.repo / name
        text = path.read_text()
        self.assertIn(old, text)
        path.write_text(text.replace(old, new, 1))

    def assert_refused(self, message: str, **extra: str) -> None:
        result = self.build(**extra)
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertIn(message, result.stderr)
        self.assertFalse(self.zip.exists())
        self.assertFalse((self.out / "SHA256SUMS").exists())

    def test_GH147_AC5_the_zip_holds_the_site_and_the_sum_is_correct(self) -> None:
        result = self.build()
        self.assertEqual(result.returncode, 0, result.stderr)
        expected = sorted(
            ["index.html", "main.dart.js", "atode.css", "styles.css", "demo.css", *(f"fonts/{f}" for f in THEME_FONTS)]
        )
        with zipfile.ZipFile(self.zip) as archive:
            self.assertEqual(sorted(archive.namelist()), expected)
        site = self.out / "site"
        self.assertEqual(sorted(p.relative_to(site).as_posix() for p in site.rglob("*") if p.is_file()), expected)
        digest = hashlib.sha256(self.zip.read_bytes()).hexdigest()
        self.assertEqual((self.out / "SHA256SUMS").read_text(), f"{digest}  {self.zip.name}\n")
        self.assertIn("apps/web/demo/main.dart", self.log.read_text())

    def test_GH147_AC5_the_same_source_gives_the_same_bytes(self) -> None:
        self.assertEqual(self.build().returncode, 0)
        first = self.zip.read_bytes()
        self.assertEqual(self.build().returncode, 0)
        self.assertEqual(self.zip.read_bytes(), first)

    def test_GH147_AC5_an_old_zip_does_not_stay(self) -> None:
        self.out.mkdir(parents=True)
        old = self.out / "atode-web-demo-0.0.1.zip"
        old.write_bytes(b"old")
        self.assertEqual(self.build().returncode, 0)
        self.assertFalse(old.exists())

    def test_GH147_AC5_a_failed_compile_leaves_no_zip(self) -> None:
        self.assertEqual(self.build().returncode, 0)
        self.assert_refused("dart", FAKE_DART_FAILS="1")

    def test_GH147_AC5_the_release_attaches_the_zip_and_the_sums(self) -> None:
        web = tomllib.loads((ROOT / "releases.toml").read_text())["components"]["web"]
        self.assertEqual(web["build"], "web:demo")
        self.assertEqual(web["assets"], ["build/web-demo/atode-web-demo-*.zip", "build/web-demo/SHA256SUMS"])
        self.assertIn("scripts/web_demo.py", web["watch"])
        tasks = tomllib.loads((ROOT / "mise.toml").read_text())["tasks"]
        self.assertEqual(tasks["web:demo"]["run"], "python scripts/web_demo.py")

    def test_GH147_AC1b_a_page_with_a_remote_file_is_refused(self) -> None:
        for bad in ["https://cdn.example/a.css", "//cdn.example/a.css", "/a.css"]:
            with self.subTest(bad=bad):
                shutil.copy(ROOT / "apps/web/demo/index.html", self.repo / "apps/web/demo/index.html")
                self.edit("apps/web/demo/index.html", 'href="demo.css"', f'href="{bad}"')
                self.assert_refused("index.html")

    def test_GH147_AC1b_a_stylesheet_with_a_remote_file_is_refused(self) -> None:
        for bad in ["url(https://cdn.example/a.png)", "url('//cdn.example/a.png')", 'url("/a.png")', '@import "https://cdn.example/a.css";']:
            with self.subTest(bad=bad):
                shutil.copy(ROOT / "apps/web/demo/demo.css", self.repo / "apps/web/demo/demo.css")
                with (self.repo / "apps/web/demo/demo.css").open("a") as css:
                    css.write(f"\n{bad if bad.startswith('@') else f'body {{ background: {bad}; }}'}\n")
                self.assert_refused("demo.css")

    def test_GH147_AC1b_a_page_with_a_weaker_policy_is_refused(self) -> None:
        self.edit("apps/web/demo/index.html", "connect-src 'none'", "connect-src https:")
        self.assert_refused("Content-Security-Policy")

    def test_GH147_AC1b_a_script_with_another_host_is_refused(self) -> None:
        self.assert_refused("tracker.test", FAKE_DART_JS='f("https://tracker.test/x")')

    def test_GH147_AC1b_a_script_with_a_network_call_is_refused(self) -> None:
        for call in ["fetch(a)", "new XMLHttpRequest()", "navigator.sendBeacon(a)"]:
            with self.subTest(call=call):
                self.assert_refused("network call", FAKE_DART_JS=call)

    def test_GH147_AC1b_a_sample_address_is_accepted(self) -> None:
        result = self.build(FAKE_DART_JS='f("https://garden.example/x","http://www.w3.org/2000/svg")')
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_GH147_the_real_app_does_not_import_the_demo(self) -> None:
        lib = ROOT / "apps" / "web"
        for path in [lib / "web" / "main.dart", *(lib / "lib" / "src").glob("*.dart")]:
            self.assertNotRegex(path.read_text(), r"import '[^']*demo_(store|fixture|parts)", path.name)


if __name__ == "__main__":
    unittest.main()
