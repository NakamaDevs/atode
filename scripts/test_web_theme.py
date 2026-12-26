"""Tests for the shared shadcn stylesheet of the web surfaces (GH-65).

`packages/atode_web_theme/atode.css` holds the Atode theme of #60 for the
web app, the admin site, the extension pages, and the sign-in pages. These
tests read the source files only, so they need no build and no browser.
"""

from __future__ import annotations

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
THEME = ROOT / "packages" / "atode_web_theme" / "atode.css"
SIGN_IN_PAGES = ROOT / "packages" / "atode_server" / "lib" / "src" / "handoff" / "sign_in_pages.dart"

# The theme of #60, from the NakamaDevs fork of shad at commit
# f122003f3a4a4056f5cda2141f2eafbeb932c5b0: ShadZincColorScheme with
# ShadAccentScheme.cyanLight and cyanDark. The table of the spec.
LIGHT = {
    "background": "#ffffff",
    "foreground": "#09090b",
    "card": "#ffffff",
    "card-foreground": "#09090b",
    "primary": "#007595",
    "primary-foreground": "#ecfeff",
    "secondary": "#f4f4f5",
    "secondary-foreground": "#18181b",
    "muted": "#f4f4f5",
    "muted-foreground": "#71717b",
    "accent": "#f4f4f5",
    "accent-foreground": "#18181b",
    "destructive": "#e7000b",
    "border": "#e4e4e7",
    "input": "#e4e4e7",
    "ring": "#9f9fa9",
}
DARK = {
    "background": "#09090b",
    "foreground": "#fafafa",
    "card": "#18181b",
    "card-foreground": "#fafafa",
    "primary": "#005f78",
    "primary-foreground": "#ecfeff",
    "secondary": "#27272a",
    "secondary-foreground": "#fafafa",
    "muted": "#27272a",
    "muted-foreground": "#9f9fa9",
    "accent": "#27272a",
    "accent-foreground": "#fafafa",
    "destructive": "#ff6467",
    "border": "rgb(255 255 255 / 10%)",
    "input": "rgb(255 255 255 / 15%)",
    "ring": "#71717b",
}

# Each page and the stylesheet of its own that follows atode.css.
PAGES = {
    ROOT / "apps" / "web" / "web" / "index.html": "styles.css",
    ROOT / "apps" / "admin" / "web" / "index.html": "styles.css",
    ROOT / "apps" / "chrome_extension" / "web" / "index.html": "popup.css",
    ROOT / "apps" / "chrome_extension" / "web" / "options.html": "options.css",
}
APP_SHEETS = [
    ROOT / "apps" / "web" / "web" / "styles.css",
    ROOT / "apps" / "web" / "demo" / "demo.css",
    ROOT / "apps" / "admin" / "web" / "styles.css",
    ROOT / "apps" / "chrome_extension" / "web" / "popup.css",
    ROOT / "apps" / "chrome_extension" / "web" / "options.css",
]

COLOR = re.compile(r"#[0-9a-fA-F]{3,8}\b|\brgba?\(|\bhsla?\(|\boklch\(|\b(?:white|black)\b")
URL = re.compile(r"https?://")
# A color property of an app sheet takes a theme variable, or a value that
# names no color (GH65-AC3).
COLOR_PROPERTY = re.compile(r"(?<![\w-])(color|background(?:-color)?|border(?:-(?:top|right|bottom|left))?(?:-color)?|outline(?:-color)?)\s*:\s*([^;}]+)")
THEME_VALUE = re.compile(
    r"^(?:(?:[\d.]+(?:px|rem|em)?|solid|none|0)\s+)*(?:var\(--[\w-]+\)|inherit|currentColor|transparent|none|0)$"
)


def block(css: str, start: str) -> str:
    """The text between the `{` after [start] and its closing `}`."""
    at = css.index(start)
    open_at = css.index("{", at)
    depth = 0
    for i in range(open_at, len(css)):
        if css[i] == "{":
            depth += 1
        elif css[i] == "}":
            depth -= 1
            if depth == 0:
                return css[open_at + 1 : i]
    raise AssertionError(f"no closing brace after {start}")


def properties(text: str) -> dict[str, str]:
    return {m.group(1): m.group(2).strip() for m in re.finditer(r"--([\w-]+):\s*([^;]+);", text)}


def without_comments(text: str) -> str:
    return re.sub(r"/\*.*?\*/", "", text, flags=re.S)


class WebThemeTest(unittest.TestCase):
    def setUp(self) -> None:
        self.assertTrue(THEME.is_file(), f"{THEME} is missing")
        self.css = without_comments(THEME.read_text())

    def test_GH65_AC1_the_light_values_are_the_theme(self) -> None:
        root = properties(block(self.css, ":root"))
        for name, value in LIGHT.items():
            self.assertEqual(root.get(name), value, name)
        self.assertEqual(root.get("radius"), "5.8px")

    def test_GH65_AC1_the_dark_values_follow_the_system(self) -> None:
        media = block(self.css, "@media (prefers-color-scheme: dark)")
        dark = properties(block(media, ":root"))
        for name, value in DARK.items():
            self.assertEqual(dark.get(name), value, name)
        self.assertIn("color-scheme: light dark", self.css)

    def test_GH65_AC1_the_font_is_bundled_inter(self) -> None:
        faces = re.findall(r"@font-face\s*{([^}]*)}", self.css)
        sources = sorted(re.search(r"url\(\"?([^\")]+)\"?\)", face).group(1) for face in faces)
        self.assertEqual(
            sources,
            ["fonts/Inter-Medium.ttf", "fonts/Inter-Regular.ttf", "fonts/Inter-SemiBold.ttf"],
        )
        for face in faces:
            self.assertIn("font-display: swap", face)
        self.assertRegex(self.css, r"font-family:\s*\"Inter\"")

    def test_GH65_AC2_no_source_names_another_host(self) -> None:
        for path in [THEME, *PAGES, *APP_SHEETS]:
            self.assertIsNone(URL.search(path.read_text()), f"{path} names a URL")

    def test_GH65_AC3_each_page_links_the_theme_first(self) -> None:
        for page, own in PAGES.items():
            html = page.read_text()
            links = re.findall(r'<link rel="stylesheet" href="([^"]+)">', html)
            self.assertEqual(links, ["atode.css", own], page)

    def test_GH65_AC3_the_app_sheets_use_only_theme_variables(self) -> None:
        for sheet in APP_SHEETS:
            text = without_comments(sheet.read_text())
            self.assertIsNone(COLOR.search(text), f"{sheet} holds a color: {COLOR.search(text)}")
            for prop, value in COLOR_PROPERTY.findall(text):
                self.assertRegex(value.strip(), THEME_VALUE, f"{sheet}: {prop}: {value}")
            self.assertNotIn("font-family", text, sheet)

    def test_GH65_AC6_the_sign_in_style_uses_only_theme_variables(self) -> None:
        source = SIGN_IN_PAGES.read_text()
        style = source[source.index("const signInStyle = '''") : ]
        style = style[: style.index("''';")]
        self.assertIsNone(COLOR.search(without_comments(style)), "the sign-in style holds a color")
        self.assertIn('href="/atode.css"', source)
        self.assertLess(source.index('href="/atode.css"'), source.index('href="/oauth/page.css"'))

    def test_GH134_the_extension_has_the_icons_and_site_markers_of_the_web_app(self) -> None:
        web, extension = (
            (ROOT / "apps" / app / "lib" / "src" / "navigation_icons.dart").read_text() for app in ("web", "chrome_extension")
        )

        def lines(source: str) -> dict[str, str]:
            return dict(re.findall(r"^  '([\w-]+)':\s*'([^']+)',$", source, re.M))

        def function(source: str, name: str) -> str:
            start = source.index(f"Component {name}(")
            return source[start : source.index(";\n", source.index("return" if name == "siteMark" else "=>", start))]

        shared = lines(extension)
        # Only the extension has a button that marks a link unread.
        self.assertIsNotNone(shared.pop("unread", None))
        self.assertGreaterEqual(shared.keys(), {"links", "sessions", "settings"})
        self.assertLessEqual(shared.items(), lines(web).items())
        for name in ("icon", "siteMark"):
            self.assertEqual(function(extension, name), function(web, name), name)


if __name__ == "__main__":
    unittest.main()
