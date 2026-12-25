"""GH133-AC15. The shared design must stay verifiable without Node or Elyx."""
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory
import unittest

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = Path("scripts/design_tokens.py")
INPUT = Path("design/tokens/navigation.elyx")
DARK = Path("design/tokens/navigation.dark.elyx")
CACHE = Path("tools/design/navigation.json")
CSS = Path("packages/atode_web_theme/atode.css")
DART = Path("packages/atode_theme/lib/navigation_tokens.dart")
WEB = Path("apps/web/lib/src/navigation_breakpoint.dart")


class NavigationTokensTest(unittest.TestCase):
    def check(self, root):
        return subprocess.run(
            [sys.executable, str(root / SCRIPT), "--check"],
            cwd=root, capture_output=True, text=True, check=False,
        )

    def test_checked_in_outputs_match_the_design_offline(self):
        result = self.check(ROOT)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        data = json.loads((ROOT / CACHE).read_text())
        self.assertEqual(data["sizes"]["wide"], 800)
        self.assertNotEqual(data["light"]["active"], data["dark"]["active"])
        css = (ROOT / CSS).read_text()
        dart = (ROOT / DART).read_text()
        for name, value in data["sizes"].items():
            self.assertIn(f"--nav-{name}: {value}px;", css)
            first, *rest = name.split("-")
            member = first + "".join(word.title() for word in rest)
            self.assertIn(f"static const {member} = {float(value)};", dart)
        self.assertEqual(data["sizes"]["radius"], 5.8)
        self.assertIn(f'--radius: {data["sizes"]["radius"]}px;', css)
        for mode in ("light", "dark"):
            for token, base in (("page", "background"), ("ink", "foreground"), ("primary", "primary")):
                self.assertIn(f"--{base}: {data[mode][token]};", css)
            for name, color in data[mode].items():
                self.assertIn(f"--nav-{name}: {color};", css)
                self.assertIn(f"Color(0xff{color[1:]})", dart)

    def test_browser_breakpoint_matches_the_export_before_css_loads(self):
        wide = json.loads((ROOT / CACHE).read_text())["sizes"]["wide"]
        self.assertTrue((ROOT / WEB).is_file(), "Generate the browser breakpoint from the design.")
        self.assertIn(f"const narrowNavigationQuery = '(width < {wide}px)';", (ROOT / WEB).read_text())

    def test_app_and_design_references_resolve_offline(self):
        data = json.loads((ROOT / CACHE).read_text())
        names = data["sizes"].keys() | data["light"].keys()
        # A missing CSS variable otherwise drops the declaration silently.
        for source in [
            *sorted((ROOT / "apps").glob("*/web/*.css")),
            ROOT / "apps/web/lib/src/browser_navigation.dart",
            ROOT / "tools/design/viewer/viewer.css",
            *sorted((ROOT / "design").glob("*.elyx")),
        ]:
            used = set(re.findall(r"(?:--nav-|\bT\.nav\.)([a-z][a-z-]*)", source.read_text(encoding="utf-8")))
            self.assertFalse(used - names, f"{source.name} has unknown tokens {sorted(used - names)}")

    def test_viewer_offers_the_wide_and_phone_boards(self):
        boards = (ROOT / "design/navigation.elyx").read_text(encoding="utf-8")
        viewer = (ROOT / "tools/design/viewer/index.html").read_text(encoding="utf-8")
        for ref in ("library", "phone", "groups", "drawer", "preferences", "popup", "palette"):
            with self.subTest(ref=ref):
                self.assertIn(ref, re.findall(r"export (\w+) = frame", boards))
                self.assertIn(ref, re.findall(r'<option value="(\w+)">', viewer))

    def test_drift_fails_without_touching_the_files(self):
        with TemporaryDirectory() as temp:
            root = Path(temp)
            for path in (SCRIPT, INPUT, DARK, CSS, DART, WEB, CACHE):
                (root / path).parent.mkdir(exist_ok=True, parents=True)
                shutil.copyfile(ROOT / path, root / path)
            self.assertEqual(self.check(root).returncode, 0)
            for path, text, replacement in [
                (INPUT, "800px", "812px"), (DARK, "#", "#0"),
                (CSS, "--nav-wide: 800px", "--nav-wide: 750px"),
                (DART, "wide = 800.0", "wide = 780.0"),
                (WEB, "width < 800px", "width < 790px"),
                (CACHE, '"wide": 800', '"wide": 860'),
            ]:
                with self.subTest(path=str(path)):
                    file = root / path
                    original = file.read_text()
                    changed = original.replace(text, replacement, 1)
                    self.assertNotEqual(changed, original)
                    file.write_text(changed)
                    result = self.check(root)
                    self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
                    self.assertIn("design:sync", result.stdout + result.stderr)
                    self.assertEqual(file.read_text(), changed)
                    file.write_text(original)


if __name__ == "__main__":
    unittest.main()
