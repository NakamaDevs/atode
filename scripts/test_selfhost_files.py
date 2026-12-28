"""Static checks of the self-hosting files (GH-113). Run with `mise run scripts:test`."""

from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SELFHOST = ROOT / "deploy" / "selfhost"
GUIDE = ROOT / "docs" / "self-hosting.md"
DIGEST = re.compile(r"@sha256:[0-9a-f]{64}$")


def compose_config(**values: str) -> subprocess.CompletedProcess[str]:
    """Reads compose.yaml alone in an empty folder, as a new user has it."""
    env = {k: v for k, v in os.environ.items() if not k.startswith(("ATODE_", "COMPOSE_"))}
    with tempfile.TemporaryDirectory() as folder:
        shutil.copy(SELFHOST / "compose.yaml", folder)
        return subprocess.run(
            ["docker", "compose", "config", "--format", "json"],
            cwd=folder, env={**env, **values}, capture_output=True, text=True, check=False,
        )


class SelfhostComposeTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        result = compose_config(ATODE_DB_PASSWORD="synthetic")
        if result.returncode != 0:
            raise AssertionError(result.stderr)
        cls.config = json.loads(result.stdout)
        cls.services = cls.config["services"]

    def test_GH113_AC1_two_services_pinned_by_digest(self) -> None:
        self.assertEqual(set(self.services), {"postgres", "server"})
        for service in self.services.values():
            self.assertRegex(service["image"], DIGEST)
            self.assertEqual(service["restart"], "unless-stopped")
        self.assertTrue(
            self.services["server"]["image"].startswith("ghcr.io/nakamadevs/atode-server@")
        )

    def test_GH113_AC1_postgres_is_the_image_of_the_main_server(self) -> None:
        self.assertIn(
            self.services["postgres"]["image"],
            (ROOT / "deploy" / "compose.yaml").read_text(encoding="utf-8"),
        )

    def test_GH113_AC1_only_the_server_publishes_a_port_on_loopback(self) -> None:
        self.assertNotIn("ports", self.services["postgres"])
        ports = self.services["server"]["ports"]
        self.assertEqual(
            [(p["host_ip"], p["published"], p["target"]) for p in ports],
            [("127.0.0.1", "8080", 8080)],
        )

    def test_GH113_AC1_the_defaults_are_localhost(self) -> None:
        env = self.services["server"]["environment"]
        self.assertEqual(env["SERVERPOD_API_SERVER_PUBLIC_SCHEME"], "http")
        self.assertEqual(env["SERVERPOD_API_SERVER_PUBLIC_HOST"], "localhost")
        self.assertEqual(env["SERVERPOD_API_SERVER_PUBLIC_PORT"], "8080")

    def test_GH113_AC1_the_public_port_follows_the_local_port(self) -> None:
        result = compose_config(ATODE_DB_PASSWORD="synthetic", ATODE_PORT="9090")
        server = json.loads(result.stdout)["services"]["server"]
        self.assertEqual(server["ports"][0]["published"], "9090")
        self.assertEqual(server["environment"]["SERVERPOD_API_SERVER_PUBLIC_PORT"], "9090")

    def test_GH113_AC1_no_value_of_the_owner(self) -> None:
        for name in ("compose.yaml", ".env.example"):
            text = (SELFHOST / name).read_text(encoding="utf-8")
            for value in ("nakamadevs.com", "exe.xyz", "exedev", "303818", "SZP43QR59Q", "hectorddmx"):
                self.assertNotIn(value, text, name)

    def test_GH168_the_extension_ids_are_the_ones_of_the_main_server(self) -> None:
        main = (ROOT / "deploy" / "compose.yaml").read_text(encoding="utf-8")
        ids = self.services["server"]["environment"]["ATODE_EXTENSION_IDS"]
        line = next(line for line in main.splitlines() if "ATODE_EXTENSION_IDS:" in line and not line.lstrip().startswith("#"))
        # First the manifest ID of the GitHub ZIP, then the Chrome Web Store
        # item (#84). test_deploy_files.py checks both IDs.
        self.assertEqual(line.split(":", 1)[1].strip(), ids)
        self.assertEqual(len(ids.split(",")), 2)

    def test_GH113_AC2_a_missing_password_stops_compose(self) -> None:
        result = compose_config()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("ATODE_DB_PASSWORD", result.stderr)

    def test_GH113_AC2_the_example_sets_no_password(self) -> None:
        lines = (SELFHOST / ".env.example").read_text(encoding="utf-8").splitlines()
        self.assertEqual([x for x in lines if x.startswith("ATODE_DB_PASSWORD")], [])

    def test_every_variable_of_the_example_is_in_the_compose_file(self) -> None:
        example = (SELFHOST / ".env.example").read_text(encoding="utf-8")
        compose = (SELFHOST / "compose.yaml").read_text(encoding="utf-8")
        names = set(re.findall(r"^(?:# )?(ATODE_[A-Z_]+)=", example, re.MULTILINE))
        self.assertEqual(names, set(re.findall(r"\$\{(ATODE_[A-Z_]+)", compose)))


class SelfhostGuideTest(unittest.TestCase):
    def test_GH168_the_guide_names_both_builds_and_the_update(self) -> None:
        text = " ".join(GUIDE.read_text(encoding="utf-8").split())
        row = next(x for x in GUIDE.read_text(encoding="utf-8").splitlines() if x.startswith("| Chrome extension |"))
        self.assertIn("Chrome Web Store", row)
        self.assertIn("GitHub release", row)
        self.assertIn("If you started your server before", text)

    def test_GH113_AC9_the_site_and_the_docs_link_to_the_guide(self) -> None:
        self.assertTrue(GUIDE.is_file())
        site = (ROOT / "site" / "index.html").read_text(encoding="utf-8")
        self.assertIn("blob/main/docs/self-hosting.md", site)
        self.assertNotIn("There is no ready setup yet", site)
        for page in ("README.md", "docs/data-ownership.md"):
            self.assertIn("self-hosting.md", (ROOT / page).read_text(encoding="utf-8"), page)


if __name__ == "__main__":
    unittest.main()
