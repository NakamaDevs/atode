"""Tests for scripts/atode-hosts.sh (GH31-AC9).

Run with `mise run scripts:test`. The file sets the public URL and the ssh
host that the deploy and evidence scripts use, in one place.
"""

from __future__ import annotations

import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
HOSTS = ROOT / "scripts" / "atode-hosts.sh"
SCRIPTS = ("deploy.sh", "rollback.sh", "smoke.sh", "e2e-deployed.sh", "rate-limit-deployed.sh", "github-deployment.sh")


def hosts(**env: str) -> tuple[str, str, str]:
    with tempfile.TemporaryDirectory() as home:
        # No GIT_* variable and a temporary HOME, as for any test that may run git.
        base = {"PATH": "/usr/bin:/bin", "HOME": home}
        out = subprocess.run(
            ["sh", "-c", f'. "{HOSTS}"; printf "%s\\n%s\\n%s\\n" "$ATODE_PUBLIC_URL" "$ATODE_DEPLOY_HOST" "$ATODE_LEGACY_URL"'],
            capture_output=True, text=True, check=True, env={**base, **env},
        ).stdout.splitlines()
    return out[0], out[1], (out[2] if len(out) > 2 else "")


class AtodeHostsTest(unittest.TestCase):
    def test_GH31_AC9_the_defaults_are_the_new_name_and_the_vm(self) -> None:
        self.assertEqual(
            hosts(), ("https://atode.nakamadevs.com", "atode-hdd.exe.xyz", "https://atode-hdd.exe.xyz"),
        )

    def test_GH31_AC11_an_empty_legacy_url_stays_empty(self) -> None:
        self.assertEqual(hosts(ATODE_LEGACY_URL="")[2], "")

    def test_GH31_AC9_each_value_can_be_overridden(self) -> None:
        self.assertEqual(
            hosts(ATODE_PUBLIC_URL="https://example.test", ATODE_DEPLOY_HOST="vm.example.test")[:2],
            ("https://example.test", "vm.example.test"),
        )

    def test_GH31_AC9_ATODE_SMOKE_URL_is_an_alias(self) -> None:
        self.assertEqual(hosts(ATODE_SMOKE_URL="https://old.example.test")[0], "https://old.example.test")

    def test_GH31_AC9_a_trailing_slash_is_dropped(self) -> None:
        self.assertEqual(hosts(ATODE_PUBLIC_URL="https://example.test/")[0], "https://example.test")

    def test_GH31_AC9_every_script_reads_the_file_and_names_no_host(self) -> None:
        for name in SCRIPTS:
            text = (ROOT / "scripts" / name).read_text(encoding="utf-8")
            self.assertIn("atode-hosts.sh", text, name)
            self.assertNotIn("atode-hdd.exe.xyz", text, name)
            self.assertNotIn(".exe.xyz", text.replace("atode-hosts.sh", ""), name)


if __name__ == "__main__":
    unittest.main()
