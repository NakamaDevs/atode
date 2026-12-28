"""Tests for the GitHub Pages site that scripts/site-build.sh builds."""

from __future__ import annotations

import html
import re
import subprocess
import sys
import tempfile
import tomllib
import unittest
from fnmatch import fnmatch
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BLOB = re.compile(r"https://github\.com/NakamaDevs/atode/(?:blob|tree)/main/([^\"#]+)")
LINK = re.compile(r'<a [^>]*?href="([^"]+)"[^>]*>(.*?)</a>', re.S)
REPO = "https://github.com/NakamaDevs/atode"
USER = "https://nakamadevs.com/projects/atode/"
COMPONENTS = tomllib.loads((ROOT / "releases.toml").read_text())["components"]


def part(text: str, tag: str) -> str:
    """The first <tag> element of a page."""
    match = re.search(rf"<{tag}\b.*?</{tag}>", text, re.S)
    assert match, f"no <{tag}>"
    return match[0]


def plain(text: str) -> str:
    return html.unescape(re.sub(r"<[^>]+>", "", text)).strip()


class SiteBuildTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.folder = tempfile.TemporaryDirectory()
        cls.addClassCleanup(cls.folder.cleanup)
        cls.out = Path(cls.folder.name) / "site"
        subprocess.run([ROOT / "scripts" / "site-build.sh", cls.out], check=True, cwd=ROOT)
        cls.pages = {
            str(page.relative_to(cls.out)): page.read_text()
            for page in sorted(cls.out.rglob("*.html"))
        }

    def file_of(self, page: str, link: str) -> Path:
        target = (self.out / page).parent / link.partition("#")[0]
        return target / "index.html" if target.is_dir() else target

    def test_has_the_four_pages(self) -> None:
        self.assertEqual(
            list(self.pages),
            ["changelog/index.html", "docs/index.html", "index.html", "platforms/index.html"],
        )

    def test_leaves_no_placeholder(self) -> None:
        for name, text in self.pages.items():
            self.assertNotIn("{{", text, name)

    def test_every_page_has_its_own_title_and_one_h1(self) -> None:
        titles = {part(text, "title") for text in self.pages.values()}
        self.assertEqual(len(titles), len(self.pages))
        for name, text in self.pages.items():
            self.assertEqual(text.count("<h1"), 1, name)

    def test_every_local_link_and_file_exists(self) -> None:
        for name, text in self.pages.items():
            for link in re.findall(r'(?:href|src|srcset)="([^"]+)"', text):
                if link.startswith("https://"):
                    continue
                path, _, anchor = link.partition("#")
                target = self.file_of(name, link) if path else self.out / name
                self.assertTrue(target.is_file(), f"{name}: {link}")
                if anchor:
                    self.assertIn(f'id="{anchor}"', target.read_text(), f"{name}: {link}")

    def test_every_font_of_the_stylesheet_exists(self) -> None:
        fonts = re.findall(r'url\("([^"]+)"\)', (self.out / "fonts.css").read_text())
        self.assertEqual(len(fonts), 3)
        for font in fonts:
            self.assertTrue((self.out / font).is_file(), font)

    def test_gh148_ac1_top_bar(self) -> None:
        for name, text in self.pages.items():
            links = LINK.findall(part(text, "nav"))
            self.assertEqual(
                [plain(label) for _, label in links],
                ["Docs", "Self-host", "Contribute", "Platforms", "Changelog", "GitHub", "For users"],
                name,
            )
            self.assertEqual(links[5][0], REPO)
            self.assertEqual(links[6][0], USER)

    def test_gh148_ac1_top_bar_marks_the_current_page(self) -> None:
        for name, label in {"docs": "Docs", "platforms": "Platforms", "changelog": "Changelog"}.items():
            nav = part(self.pages[f"{name}/index.html"], "nav")
            self.assertEqual(re.findall(r'aria-current="page"[^>]*>([^<]+)', nav), [label])

    def test_gh148_ac2_footer(self) -> None:
        for name, text in self.pages.items():
            self.assertEqual(text.count("<footer"), 1, name)
            links = {plain(label): link for link, label in LINK.findall(part(text, "footer"))}
            self.assertEqual(
                list(links), ["GitHub", "Changelog", "User site", "Privacy", "Terms", "License (MIT)"], name
            )
            self.assertEqual(links["GitHub"], REPO)
            self.assertEqual(self.file_of(name, links["Changelog"]).resolve(),
                             (self.out / "changelog/index.html").resolve())
            self.assertEqual(links["User site"], USER)
            self.assertEqual(links["Privacy"], USER + "privacy/")
            self.assertEqual(links["Terms"], USER + "terms/")
            self.assertEqual(links["License (MIT)"], REPO + "/blob/main/LICENSE")

    def test_gh148_ac3_new_ui(self) -> None:
        gallery = ROOT / "docs" / "screenshots"
        shown = {
            self.file_of(name, link).read_bytes()
            for name, text in self.pages.items()
            for link in re.findall(r'(?:src|srcset)="([^"]+)"', part(text, "main"))
        }
        new = {(gallery / f"web-signed-in-{theme}.png").read_bytes() for theme in ("light", "dark")}
        self.assertEqual(shown, new)

    def test_gh148_ac4_home_sections(self) -> None:
        main = part(self.pages["index.html"], "main")
        sections = re.findall(r"<section\b.*?</section>", main, re.S)
        self.assertGreaterEqual(len(sections), 4)
        for section in sections:
            self.assertEqual(len(re.findall(r"<h[12]\b", section)), 1, section[:80])
            self.assertEqual(len(re.findall(r"<picture\b|<pre\b", section)), 1, section[:80])

    def test_gh148_ac5_code_is_true(self) -> None:
        blocks = re.findall(r'<pre data-source="([^"]+)"[^>]*>(.*?)</pre>', self.pages["index.html"], re.S)
        self.assertEqual(len(blocks), self.pages["index.html"].count("<pre"))
        for source, block in blocks:
            text = (ROOT / source).read_text()
            for line in filter(None, plain(block).splitlines()):
                self.assertIn(line, text, source)

    def test_gh148_ac6_docs_index(self) -> None:
        main = part(self.pages["docs/index.html"], "main")
        self.assertEqual(
            [plain(title) for title in re.findall(r"<h2.*?</h2>", main, re.S)],
            ["Get started", "Develop", "Self-host", "Architecture", "Release", "Reference"],
        )
        for section in re.findall(r"<section>.*?</section>", main, re.S):
            items = re.findall(r"<li>(.*?)</li>", section, re.S)
            self.assertTrue(items)
            for item in items:
                self.assertRegex(item, r'^<a href="[^"]+">[^<]+</a>\s*<p>[^\n]+\.</p>$')

    def test_gh148_ac6_every_repository_link_names_a_file_on_this_commit(self) -> None:
        for text in self.pages.values():
            for path in BLOB.findall(text):
                self.assertTrue((ROOT / path).exists(), path)

    def test_gh148_ac7_changelog_has_every_release(self) -> None:
        main = part(self.pages["changelog/index.html"], "main")
        groups = dict(re.findall(r'<section[^>]* id="([^"]+)"[^>]*>(.*?)</section>', main, re.S))
        self.assertEqual(list(groups), list(COMPONENTS))
        for name, component in COMPONENTS.items():
            source = (ROOT / component["directory"] / "CHANGELOG.md").read_text()
            releases = re.findall(r"^## \[(\d[^\]]*)\] - (\S+)$", source, re.M)
            self.assertTrue(releases, name)
            shown = re.findall(r'<b>([^<]+)</b> <time datetime="([^"]+)">', groups[name])
            self.assertEqual(shown, releases, name)
            entries = len(re.findall(r"^- ", source, re.M))
            self.assertEqual(groups[name].count("<li>"), entries, name)

    def test_gh148_ac10_static(self) -> None:
        for name, text in self.pages.items():
            self.assertNotRegex(text, r"(?i)<(script|iframe|object|embed|form)\b", name)
            self.assertNotRegex(text, r"(?i)<[^>]+\son[a-z]+=", name)
            self.assertNotRegex(text, r"(?i)javascript:|url\(", name)
            loads = re.findall(r'<(?:img|link|source)\b[^>]*(?:src|href|srcset)="([^"]*)"', text)
            self.assertTrue(loads, name)
            for load in loads:
                self.assertNotRegex(load, r"^(?:[a-z]+:|//)", name)
        for sheet in self.out.rglob("*.css"):
            self.assertNotRegex(sheet.read_text(), r"https?:|//[a-z]|@import", sheet.name)

    def test_gh148_ac11_deploy_paths(self) -> None:
        workflow = (ROOT / ".github/workflows/pages.yml").read_text()
        paths = re.findall(r"^      - (\S+)$", workflow.partition("workflow_dispatch")[0], re.M)
        read = ["site/index.html", "site/_layout.html", "scripts/site-build.sh", "scripts/site_build.py",
                "releases.toml", "apps/chrome_extension/icon/atode.svg", "packages/atode_theme/fonts/OFL.txt",
                "docs/screenshots/web-signed-in-light.png", "docs/screenshots/web-signed-in-dark.png"]
        read += [f"{component['directory']}/CHANGELOG.md" for component in COMPONENTS.values()]
        read += [str(file.relative_to(ROOT)) for folder in ("apps", "packages")
                 for file in (ROOT / folder).glob("*/pubspec.yaml")]
        for file in read:
            self.assertTrue((ROOT / file).is_file(), file)
            self.assertTrue(any(fnmatch(file, path) for path in paths), file)

    def test_gh148_ac13_who_can_take_part(self) -> None:
        main = part(self.pages["index.html"], "main")
        section = re.search(r'<section id="contribute".*?</section>', main, re.S)[0]
        before, _, steps = section.partition("<ol")
        self.assertTrue(steps)
        note = part(before[before.index('<p class="note"'):], "p")
        self.assertEqual(
            plain(note),
            "Only people with access to the repository can open issues and pull requests, or comment. "
            "You can still read the code, the issues and the board. "
            "To help, write to us through nakamadevs.com.",
        )
        self.assertEqual(LINK.findall(note), [("https://nakamadevs.com/#contact", "nakamadevs.com")])
        texts = [plain(step) for step in re.findall(r"<li>.*?</li>", steps, re.S)]
        asks = [text for text in texts if re.search(r"(?i)\bopen an?\b|comment on", text)]
        self.assertEqual(len(asks), 2)
        for text in asks:
            self.assertIn("If you have access", text)
        self.assertNotIn("your fork", plain(main))

    def test_gh148_ac14_sessions(self) -> None:
        for name in ("web", "desktop", "mobile"):
            section = re.search(rf'<section id="{name}".*?</section>', self.pages["platforms/index.html"], re.S)[0]
            self.assertRegex(part(section, "ul"), r"(?i)\bsessions?\b", name)


class ChangelogTest(unittest.TestCase):
    SOURCE = """# Changelog

Text before the first release.

## [Unreleased]

- Next <change>.

## [0.2.0] - 2026-12-10

### Added

- A new `a < b #7`
  part (#12).

### Fixed

- The list & its place.
"""

    @classmethod
    def setUpClass(cls) -> None:
        sys.path.insert(0, str(ROOT / "scripts"))
        import site_build

        cls.html = site_build.changelog_group("web", "Atode web app", cls.SOURCE)

    def test_gh148_ac8_labels_a_fix(self) -> None:
        items = [plain(item) for item in re.findall(r"<li>(.*?)</li>", self.html, re.S)]
        self.assertEqual(
            items, ["Next <change>.", "A new a < b #7 part (#12).", "Fix: The list & its place."]
        )

    def test_gh148_ac9_escapes_and_links(self) -> None:
        self.assertIn("Next &lt;change&gt;.", self.html)
        self.assertIn("<code>a &lt; b #7</code>", self.html)
        self.assertIn(f'(<a href="{REPO}/issues/12">#12</a>)', self.html)
        self.assertNotIn("issues/7", self.html)

    def test_shows_unreleased_changes_with_no_date(self) -> None:
        self.assertIn("Not released yet", self.html)
        self.assertEqual(self.html.count("<time"), 1)
        self.assertIn('<time datetime="2026-12-10">10 December 2026</time>', self.html)


if __name__ == "__main__":
    unittest.main()
