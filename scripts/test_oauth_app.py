"""Check the public OAuth values and browser launch without opening a browser."""

import os
from pathlib import Path
import subprocess
import tempfile
import tomllib
import unittest

ROOT = Path(__file__).resolve().parent.parent
FORM = "https://github.com/organizations/NakamaDevs/settings/applications/new"
PRODUCTION = {
    "application_name": "Atode",
    "homepage_url": "https://atode.nakamadevs.com",
    "description": "Read-later app: save links and read them later.",
    "callback_url": "https://atode.nakamadevs.com/auth/github/callback",
    "extra_callback_urls": ["https://atode-hdd.exe.xyz/auth/github/callback"],
    "device_flow": False,
}


@unittest.skipUnless(os.name == "posix", "requires a POSIX shell")
class OAuthAppTest(unittest.TestCase):
    def test_production_values(self):
        with (ROOT / "deploy/oauth-apps.toml").open("rb") as values:
            self.assertEqual(tomllib.load(values)["production"], PRODUCTION)

    def test_opens_form_only_for_known_app(self):
        with tempfile.TemporaryDirectory() as directory:
            temp = Path(directory)
            fake_browser = '#!/bin/sh\nprintf "%s\\n" "$@" > "$BROWSER_LOG"\n'
            for opener in ("open", "xdg-open"):
                path = temp / opener
                path.write_text(fake_browser)
                path.chmod(0o700)

            log = temp / "browser"
            env = {
                "PATH": os.pathsep.join((directory, os.environ["PATH"])),
                "BROWSER_LOG": str(log),
                "HOME": directory,
            }
            command = ["sh", str(ROOT / "scripts/oauth-app.sh")]
            for args in ([], ["unknown"], ["production", "extra"]):
                with self.subTest(args=args):
                    result = subprocess.run(
                        command + args, cwd=temp, env=env, capture_output=True
                    )
                    self.assertNotEqual(result.returncode, 0)
                    self.assertFalse(log.exists())

            result = subprocess.run(
                command + ["production"],
                cwd=temp,
                env=env,
                capture_output=True,
                text=True,
                check=True,
            )
            self.assertEqual(log.read_text().splitlines(), [FORM])
            for label, key in (
                ("Application name", "application_name"),
                ("Homepage URL", "homepage_url"),
                ("Application description", "description"),
                ("Authorization callback URL", "callback_url"),
            ):
                self.assertIn(f"{label}: {PRODUCTION[key]}\n", result.stdout)
            self.assertIn("Enable Device Flow: unchecked\n", result.stdout)
            # GH-31: GitHub's form takes one callback URL. The helper names each
            # extra one, to add on the app's page after it is created.
            for extra in PRODUCTION["extra_callback_urls"]:
                self.assertIn(
                    f"Extra callback URL (add after you create the app): {extra}\n",
                    result.stdout,
                )
            self.assertIn(FORM, result.stdout)
