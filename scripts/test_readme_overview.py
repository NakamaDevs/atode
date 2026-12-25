"""Tests for scripts/readme_overview.py (GH-46, the README overview)."""

from __future__ import annotations

import json
import shutil
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "scripts"))

import readme_overview as overview  # noqa: E402


def component(slug: str, name: str, parent: str | None = None) -> dict:
    return {"id": f"id-{slug}", "slug": slug, "name": name, "parent": f"id-{parent}" if parent else None, "type": "module"}


def connection(source: str, target: str, name: str, direction: str = "forward") -> dict:
    return {"name": name, "direction": direction, "from": {"componentId": f"id-{source}"}, "to": {"componentId": f"id-{target}"}}


def small_map() -> overview.Map:
    return overview.Map(
        {
            "components": [
                component("app", "App"),
                component("server", "Server"),
                component("db", "Database"),
                component("app-view", "View", "app"),
                component("app-store", 'The "local" store', "app"),
                component("server-api", "API", "server"),
            ],
            "connections": [
                connection("app-view", "app-store", "reads, writes", "both"),
                connection("app-store", "server-api", "sync"),
                connection("server-api", "db", "SQL"),
                connection("server-api", "db", "SQL"),
            ],
        }
    )


class FlowchartTest(unittest.TestCase):
    def test_gh46_ac12_a_level_holds_its_children_the_far_ends_and_each_name(self) -> None:
        atlas = small_map()
        chart = overview.level_flowchart(atlas, atlas.by_id["id-app"])
        self.assertEqual(
            chart.splitlines(),
            [
                "flowchart LR",
                '    subgraph app["App"]',
                '        app_view["View"]',
                '        app_store["The #quot;local#quot; store"]',
                "    end",
                '    server_api["API (Server)"]',
                '    app_view <-->|"reads, writes"| app_store',
                '    app_store -->|"sync"| server_api',
            ],
        )

    def test_gh46_ac12_a_far_end_at_the_top_level_keeps_its_name(self) -> None:
        atlas = small_map()
        chart = overview.level_flowchart(atlas, atlas.by_id["id-server"])
        self.assertIn('    db["Database"]', chart)
        self.assertIn('    app_store["The #quot;local#quot; store (App)"]', chart)
        self.assertEqual(chart.count('|"SQL"|'), 2)

    def test_gh46_ac13_the_overview_lifts_connections_to_the_top_level(self) -> None:
        chart = overview.overview_flowchart(small_map())
        self.assertEqual(
            chart.splitlines(),
            [
                "flowchart LR",
                '    app["App"]',
                '    server["Server"]',
                '    db["Database"]',
                '    app -->|"sync"| server',
                '    server -->|"SQL"| db',
            ],
        )

    def test_gh46_ac12_the_levels_are_the_top_components_with_children(self) -> None:
        self.assertEqual([c["slug"] for c in small_map().levels()], ["app", "server"])


class RepositoryCopy(unittest.TestCase):
    """A copy of the files that the generator reads, to break one at a time."""

    FILES = [
        "README.md",
        "mise.toml",
        "pubspec.lock",
        "deploy/compose.yaml",
        "deploy/Dockerfile",
        "scripts/server-db-up.sh",
        "apps/chrome_extension/web/manifest.json",
        overview.MAP,
        overview.COMPONENTS,
    ]

    def setUp(self) -> None:
        self.root = Path(self.enterContext(tempfile.TemporaryDirectory()))
        for name in self.FILES:
            (self.root / name).parent.mkdir(parents=True, exist_ok=True)
            shutil.copy(ROOT / name, self.root / name)
        for folder in (overview.GALLERY, overview.LEVEL_IMAGES):
            shutil.copytree(ROOT / folder, self.root / folder)
        atlas = overview.Map(json.loads((ROOT / overview.MAP).read_text(encoding="utf-8"))["document"])
        files = [entry["file"] for entry in overview.load_entries(ROOT, atlas)["components"].values()]
        for name in files:
            if (ROOT / name).is_dir():
                (self.root / name).mkdir(parents=True, exist_ok=True)
        for name in files:
            if not (ROOT / name).is_dir():
                (self.root / name).parent.mkdir(parents=True, exist_ok=True)
                (self.root / name).touch()

    def edit(self, name: str, old: str, new: str) -> None:
        path = self.root / name
        text = path.read_text(encoding="utf-8")
        self.assertIn(old, text)
        path.write_text(text.replace(old, new, 1), encoding="utf-8")

    def render(self) -> str:
        return overview.render(self.root, (self.root / "README.md").read_text(encoding="utf-8"))


class EntriesTest(RepositoryCopy):
    def test_gh46_ac14_a_map_component_with_no_entry_fails(self) -> None:
        self.edit(overview.COMPONENTS, "[components.ext-saver]", "[components.ext-saver-old]")
        with self.assertRaises(overview.OverviewError) as raised:
            self.render()
        self.assertIn("no entry for the map component `ext-saver`", str(raised.exception))
        self.assertIn("`ext-saver-old`, which is not in the map", str(raised.exception))

    def test_gh46_ac14_an_entry_with_a_missing_file_fails(self) -> None:
        (self.root / "apps/web/lib/src/app_view.dart").unlink()
        with self.assertRaises(overview.OverviewError) as raised:
            self.render()
        self.assertIn("the file of `web-view` does not exist", str(raised.exception))

    def test_gh46_ac14_a_level_with_no_image_fails(self) -> None:
        (self.root / overview.LEVEL_IMAGES / "level-web-app.jpg").unlink()
        with self.assertRaises(overview.OverviewError):
            self.render()


class StackTest(RepositoryCopy):
    def test_gh46_ac15_each_version_comes_from_its_file(self) -> None:
        self.edit("mise.toml", '" = "3.', '" = "9.')
        self.edit("apps/chrome_extension/web/manifest.json", '"minimum_chrome_version": "', '"minimum_chrome_version": "9')
        self.edit("scripts/server-db-up.sh", "image=postgres:", "image=postgres:99-")
        rows = {(part, technology): version for part, technology, version, _ in overview.stack_rows(self.root)}
        self.assertRegex(rows[("All code", "Dart SDK")], r"^9\.\d+\.\d+$")
        self.assertRegex(rows[("Chrome extension", "Chrome Manifest")], r"^V3, Chrome 9\d+ or later$")
        self.assertRegex(rows[("Database, local and tests", "Postgres image")], r"^`postgres:99-[^@]+@sha256:[0-9a-f]{12}`$")

    def test_gh46_ac15_the_locked_versions_are_those_of_pubspec_lock(self) -> None:
        lock = (ROOT / "pubspec.lock").read_text(encoding="utf-8")
        for _, technology, version, source in overview.stack_rows(ROOT):
            if source == "`pubspec.lock`":
                with self.subTest(technology=technology):
                    self.assertRegex(version, r"^\d+\.\d+\.\d+")
                    self.assertIn(f'version: "{version}"', lock)

    def test_gh46_ac15_node_and_aspire_show_only_when_mise_pins_them(self) -> None:
        tools = self.root / "mise.toml"
        text = "\n".join(line for line in tools.read_text(encoding="utf-8").splitlines() if not line.startswith(("node =", "aspire =")))
        tools.write_text(text + "\n", encoding="utf-8")
        self.assertEqual(overview._dev_stack_rows(self.root), [])
        self.assertIn("Node is not in the repository.", overview.stack_block(self.root))
        tools.write_text(text.replace("[tools]\n", '[tools]\nnode = "9.8.7"\naspire = "6.5.4"\n', 1) + "\n", encoding="utf-8")
        self.assertEqual([row[2] for row in overview._dev_stack_rows(self.root)], ["6.5.4", "9.8.7"])
        self.assertIn("No part that ships uses it.", overview.stack_block(self.root))

    def test_gh36_the_stack_lists_the_sentry_cli_of_local_debugging(self) -> None:
        rows = {(part, technology): version for part, technology, version, _ in overview.stack_rows(ROOT)}
        self.assertEqual(rows[("Local debugging", "Sentry CLI, for `sentry local`")], "4.0.0")
        tools = self.root / "mise.toml"
        text = tools.read_text(encoding="utf-8")
        text = "\n".join(line for line in text.splitlines() if not line.startswith('"github:getsentry/toolkit['))
        tools.write_text(text + "\n", encoding="utf-8")
        self.assertEqual(overview._debugging_rows(self.root), [])

    def test_gh46_ac15_each_row_names_a_source_that_exists(self) -> None:
        for part, _, version, source in overview.stack_rows(ROOT):
            with self.subTest(part=part):
                self.assertTrue(version)
                self.assertTrue((ROOT / source.strip("`")).is_file())

    def test_gh46_ac15_a_source_that_cannot_be_read_is_an_error(self) -> None:
        self.edit("deploy/compose.yaml", "postgres@sha256", "database@sha256")
        with self.assertRaises(overview.OverviewError) as raised:
            self.render()
        self.assertIn("deploy/compose.yaml", str(raised.exception))

    def test_gh46_ac15_a_package_that_is_not_locked_is_an_error(self) -> None:
        self.edit("pubspec.lock", "  jaspr:\n", "  jaspr_gone:\n")
        with self.assertRaises(overview.OverviewError):
            self.render()


class ScreenshotsBlockTest(RepositoryCopy):
    def test_gh46_ac17_the_versions_come_from_the_gallery_page(self) -> None:
        self.edit(f"{overview.GALLERY}/README.md", "- Chrome extension ", "- Chrome extension 9.9.9-test-")
        block = overview.screenshots_block(self.root)
        self.assertIn("the Chrome extension 9.9.9-test-", block)

    def test_gh133_ac1_the_home_caption_matches_the_gallery(self) -> None:
        image = "web-signed-in-light.png"
        caption = next(text for file, _, text in overview.SHOWN if file == image)
        gallery = (self.root / overview.GALLERY / "README.md").read_text(encoding="utf-8")
        self.assertIn(f"![{caption}]({image})", gallery.splitlines())

    def test_gh46_ac17_each_shown_image_is_in_the_gallery(self) -> None:
        for file, component, _ in overview.SHOWN:
            self.assertTrue((ROOT / overview.GALLERY / file).is_file(), file)
            self.assertIn(component, overview.GALLERY_COMPONENTS)
        (self.root / overview.GALLERY / overview.SHOWN[0][0]).unlink()
        with self.assertRaises(overview.OverviewError):
            self.render()


    def test_gh66_ac5_the_block_names_the_six_versions(self) -> None:
        for name in overview.GALLERY_COMPONENTS:
            self.edit(f"{overview.GALLERY}/README.md", f"- {name} ", f"- {name} 9.9.9-test-")
        block = overview.screenshots_block(self.root)
        self.assertEqual(
            overview.GALLERY_COMPONENTS,
            ("Chrome extension", "Web app", "Admin app", "Server", "Desktop app", "Mobile app"),
        )
        intro = block.split("\n\n", 1)[0].replace("\n", " ")
        for name in overview.GALLERY_COMPONENTS:
            self.assertRegex(intro, rf"(?i)\b{name} 9\.9\.9-test-")

    def test_gh66_ac5_a_gallery_page_without_a_version_is_an_error(self) -> None:
        for name in ("Desktop app", "Mobile app", "Admin app"):
            with self.subTest(name=name):
                page = self.root / overview.GALLERY / "README.md"
                before = page.read_text(encoding="utf-8")
                page.write_text(before.replace(f"- {name} ", f"- Not {name} "), encoding="utf-8")
                with self.assertRaises(overview.OverviewError):
                    overview.screenshots_block(self.root)
                page.write_text(before, encoding="utf-8")

    def test_gh90_ac5_a_released_version_shows_as_the_version(self) -> None:
        self.edit(f"{overview.GALLERY}/README.md", "- Web app ", "- Web app 7.7.7, released\n- Old web app ")
        versions = overview.gallery_versions(self.root)
        self.assertEqual(versions["Web app"], "7.7.7")
        block = overview.screenshots_block(self.root)
        self.assertIn("the web app 7.7.7,", block)

    def test_gh90_ac5_another_state_shows_in_parentheses(self) -> None:
        self.edit(
            f"{overview.GALLERY}/README.md",
            "- Server ",
            "- Server 7.7.8, with changes after the release\n- Old server ",
        )
        self.edit(f"{overview.GALLERY}/README.md", "- Mobile app ", "- Mobile app 7.7.9, not released yet\n- Old mobile app ")
        versions = overview.gallery_versions(self.root)
        self.assertEqual(versions["Server"], "7.7.8 (with changes after the release)")
        self.assertEqual(versions["Mobile app"], "7.7.9 (not released yet)")
        block = overview.screenshots_block(self.root)
        self.assertIn("the server 7.7.8 (with changes after the release)", block.replace("\n", " "))
        self.assertIn("Mobile app 7.7.9 (not released yet).", block)

    def test_gh90_ac5_an_unknown_state_is_an_error(self) -> None:
        self.edit(f"{overview.GALLERY}/README.md", "- Web app ", "- Web app 7.7.7, maybe\n- Old web app ")
        with self.assertRaises(overview.OverviewError):
            overview.gallery_versions(self.root)

    def test_gh66_ac6_the_readme_shows_each_surface_and_a_dark_image(self) -> None:
        shown = {component for _, component, _ in overview.SHOWN}
        self.assertEqual(shown, {"Chrome extension", "Web app", "Admin app", "Desktop app", "Mobile app"})
        self.assertTrue(any(file.endswith("-dark.png") for file, _, _ in overview.SHOWN))
        self.assertNotIn("they are plain", (ROOT / "README.md").read_text(encoding="utf-8"))


class ReadmeTest(RepositoryCopy):
    def test_gh46_ac16_the_committed_readme_is_current(self) -> None:
        readme = (ROOT / "README.md").read_text(encoding="utf-8")
        self.assertEqual(
            overview.render(ROOT, readme), readme, "README.md is not current. Run `mise run readme:overview` and commit the result."
        )

    def test_gh46_ac16_a_version_change_makes_the_readme_stale(self) -> None:
        before = (self.root / "README.md").read_text(encoding="utf-8")
        self.edit("mise.toml", '" = "3.', '" = "9.')
        self.assertNotEqual(self.render(), before)

    def test_gh46_ac16_a_missing_marker_is_an_error(self) -> None:
        self.edit("README.md", "<!-- generated:stack:end -->", "")
        with self.assertRaises(overview.OverviewError):
            self.render()

    def test_gh46_ac16_text_outside_the_blocks_stays(self) -> None:
        self.edit("README.md", "# Atode\n", "# Atode\n\nA line by hand.\n")
        self.assertIn("# Atode\n\nA line by hand.\n", self.render())

    def test_gh46_ac18_the_sections_are_in_the_owner_order(self) -> None:
        readme = (ROOT / "README.md").read_text(encoding="utf-8")
        wanted = [
            "**Work in progress.**",
            "\n## Screenshots\n",
            "\n## Architecture\n",
            "\n### Overview\n",
            "\n### Chrome extension\n",
            "\n### Web app\n",
            "\n### Atode server\n",
            "\n## Stack and versions\n",
        ]
        places = [readme.find(text) for text in wanted]
        self.assertNotIn(-1, places)
        self.assertEqual(places, sorted(places))
        self.assertEqual(readme.count("```mermaid"), 4)

    def test_gh46_ac18_each_level_image_is_under_300_kb(self) -> None:
        # GH52: the labeled captures are JPEG files, and no old PNG stays.
        images = sorted(path for path in (ROOT / overview.LEVEL_IMAGES).iterdir() if path.is_file())
        self.assertEqual([image.name for image in images], ["level-atode-server.jpg", "level-chrome-extension.jpg", "level-web-app.jpg"])
        for image in images:
            self.assertLess(image.stat().st_size, 300 * 1024, image.name)
            self.assertEqual(image.read_bytes()[:3], b"\xff\xd8\xff", image.name)

    def test_gh52_the_readme_says_how_the_labels_were_captured(self) -> None:
        readme = (ROOT / "README.md").read_text(encoding="utf-8")
        block = readme[readme.index("<!-- generated:architecture:start -->"):readme.index("<!-- generated:architecture:end -->")]
        self.assertTrue((ROOT / overview.PIN_SCRIPT).is_file())
        self.assertEqual(overview.PIN_SCRIPT, "scripts/celesketch-pin-labels.js")
        self.assertIn(f"[`{overview.PIN_SCRIPT}`]({overview.PIN_SCRIPT})", block)
        self.assertIn("Link to the top level", block)
        self.assertNotIn("mouse pointer", readme)
        self.assertEqual(block.count(".jpg)"), 3)
        self.assertNotIn("level-atode-server.png", readme)

    def test_gh46_ac12_the_real_charts_name_every_component_and_connection(self) -> None:
        document = json.loads((ROOT / overview.MAP).read_text(encoding="utf-8"))["document"]
        atlas = overview.Map(document)
        charts = "\n".join(overview.level_flowchart(atlas, level) for level in atlas.levels())
        for part in document["components"]:
            if part["parent"] is not None:
                self.assertIn(f'{overview.node_id(part["slug"])}["{part["name"]}', charts)
        for link in document["connections"]:
            self.assertIn(f'|"{link["name"]}"|', charts + overview.overview_flowchart(atlas))


if __name__ == "__main__":
    unittest.main()
