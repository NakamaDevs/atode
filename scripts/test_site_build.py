"""Tests for the GitHub Pages site that scripts/site-build.sh builds."""

from __future__ import annotations

import re
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BLOB = re.compile(r"https://github\.com/NakamaDevs/atode/(?:blob|tree)/main/([^\"#]+)")


class SiteBuildTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.folder = tempfile.TemporaryDirectory()
        cls.addClassCleanup(cls.folder.cleanup)
        cls.out = Path(cls.folder.name) / "site"
        subprocess.run([ROOT / "scripts" / "site-build.sh", cls.out], check=True, cwd=ROOT)
        cls.pages = sorted(cls.out.rglob("*.html"))

    def test_has_the_landing_page_and_the_platform_page(self) -> None:
        names = [str(page.relative_to(self.out)) for page in self.pages]
        self.assertEqual(names, ["index.html", "platforms/index.html"])

    def test_every_local_link_and_file_exists(self) -> None:
        for page in self.pages:
            for link in re.findall(r'(?:href|src)="([^"$]+)"', page.read_text()):
                if link.startswith("https://"):
                    continue
                path, _, anchor = link.partition("#")
                target = (page.parent / path).resolve() if path else page
                target = target / "index.html" if target.is_dir() else target
                self.assertTrue(target.is_file(), f"{page.name}: {link}")
                if anchor:
                    self.assertIn(f'id="{anchor}"', target.read_text())

    def test_every_font_of_the_stylesheet_exists(self) -> None:
        fonts = re.findall(r'url\("([^"]+)"\)', (self.out / "fonts.css").read_text())
        self.assertEqual(len(fonts), 3)
        for font in fonts:
            self.assertTrue((self.out / font).is_file(), font)

    def test_every_repository_link_names_a_file_on_this_commit(self) -> None:
        for page in self.pages:
            for path in BLOB.findall(page.read_text()):
                self.assertTrue((ROOT / path).exists(), path)

    def test_loads_nothing_from_another_host(self) -> None:
        for page in self.pages:
            text = page.read_text()
            loads = re.findall(r'<(?:script|img|link|iframe)[^>]*(?:src|href)="(https?:|//)', text)
            self.assertEqual(loads, [], page.name)


if __name__ == "__main__":
    unittest.main()
