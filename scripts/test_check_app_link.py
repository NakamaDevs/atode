"""Tests of scripts/check_app_link.py (GH22-AC16)."""

from __future__ import annotations

import subprocess
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path

SCRIPT = Path(__file__).resolve().parent / "check_app_link.py"
HOST = "atode.nakamadevs.com"


class CheckAppLinkTest(unittest.TestCase):
    def check(self, *strings: str, entry: str = "AndroidManifest.xml", encoding: str = "utf-8") -> tuple[int, str]:
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "app.zip"
            with zipfile.ZipFile(path, "w") as archive:
                archive.writestr(entry, b"\0\0".join(text.encode(encoding) for text in strings))
            done = subprocess.run([sys.executable, str(SCRIPT), str(path)], capture_output=True, text=True)
            return done.returncode, done.stderr

    def test_the_production_host_passes_in_an_apk_and_in_a_bundle(self) -> None:
        for encoding in ("utf-8", "utf-16-le"):
            self.assertEqual(self.check("0.10.0", HOST, encoding=encoding), (0, ""))
        self.assertEqual(self.check(HOST, entry="base/manifest/AndroidManifest.xml"), (0, ""))

    def test_the_host_of_the_test_build_stops(self) -> None:
        for other in ("127.0.0.1", "localhost", "10.0.2.2"):
            for encoding in ("utf-8", "utf-16-le"):
                for strings in ((other,), (HOST, other)):
                    with self.subTest(strings=strings, encoding=encoding):
                        code, error = self.check(*strings, encoding=encoding)
                        self.assertEqual(code, 1)
                        self.assertIn(other, error)

    def test_a_manifest_without_the_production_host_stops(self) -> None:
        code, error = self.check("com.nakamadevs.atode")
        self.assertEqual(code, 1)
        self.assertIn(HOST, error)

    def test_a_file_without_a_manifest_stops(self) -> None:
        self.assertEqual(self.check(HOST, entry="other.xml")[0], 1)


if __name__ == "__main__":
    unittest.main()
