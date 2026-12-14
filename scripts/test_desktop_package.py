"""Tests for the packages of the desktop app (issue #30, GH30-AC12,
GH30-AC18, GH30-AC19). Run with `mise run scripts:test`.

scripts/desktop_package.py runs on fake bundles in a temporary folder: a
fake app binary and a fake `atode` script. It needs no Flutter, no Dart,
and no dpkg: the test reads the .deb back with its own `ar` reader.
"""

from __future__ import annotations

import io
import os
import stat
import subprocess
import sys
import tarfile
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCRIPT = ROOT / "scripts" / "desktop_package.py"
VERSION = "0.1.0"


def run(*args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, "-I", str(SCRIPT), *args],
        capture_output=True,
        text=True,
        check=False,
    )


def executable(path: Path, text: str = "#!/bin/sh\necho fake\n") -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text)
    path.chmod(0o755)


def read_ar(data: bytes) -> dict[str, bytes]:
    """The members of an `ar` archive, as dpkg reads them."""
    assert data[:8] == b"!<arch>\n", data[:8]
    members: dict[str, bytes] = {}
    at = 8
    while at < len(data):
        header = data[at : at + 60]
        name = header[:16].decode().strip().rstrip("/")
        size = int(header[48:58].decode().strip())
        assert header[58:60] == b"`\n"
        members[name] = data[at + 60 : at + 60 + size]
        at += 60 + size + (size % 2)
    return members


class LinuxPackageTest(unittest.TestCase):
    def setUp(self) -> None:
        self.temp = Path(tempfile.mkdtemp())
        self.bundle = self.temp / "bundle"
        executable(self.bundle / "atode-desktop")
        (self.bundle / "lib").mkdir()
        (self.bundle / "lib" / "libapp.so").write_bytes(b"fake")
        (self.bundle / "data" / "flutter_assets").mkdir(parents=True)
        self.icon = self.temp / "icon.png"
        self.icon.write_bytes(b"\x89PNG fake")
        self.out = self.temp / "out"

    def tearDown(self) -> None:
        subprocess.run(["rm", "-rf", str(self.temp)], check=True)

    def package(self) -> subprocess.CompletedProcess[str]:
        return run(
            "linux",
            "--bundle",
            str(self.bundle),
            "--version",
            VERSION,
            "--icon",
            str(self.icon),
            "--out",
            str(self.out),
        )

    def test_gh30_ac12_a_bundle_with_no_atode_binary_fails(self) -> None:
        result = self.package()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("bin/atode", result.stderr)
        self.assertFalse(self.out.exists() and any(self.out.iterdir()))

    def test_gh30_ac12_the_atode_binary_must_be_executable(self) -> None:
        (self.bundle / "bin").mkdir()
        (self.bundle / "bin" / "atode").write_text("not executable")
        result = self.package()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("bin/atode", result.stderr)

    def test_gh30_ac19_writes_the_deb_the_tarball_and_sums(self) -> None:
        executable(self.bundle / "bin" / "atode")
        result = self.package()
        self.assertEqual(result.returncode, 0, result.stderr)
        deb = self.out / f"atode-desktop_{VERSION}_amd64.deb"
        tarball = self.out / f"atode-desktop-{VERSION}-linux-x64.tar.gz"
        sums = (self.out / "SHA256SUMS").read_text()
        self.assertIn(deb.name, sums)
        self.assertIn(tarball.name, sums)

        with tarfile.open(tarball) as archive:
            names = archive.getnames()
            top = f"atode-desktop-{VERSION}"
            self.assertIn(f"{top}/atode-desktop", names)
            self.assertIn(f"{top}/bin/atode", names)
            mode = archive.getmember(f"{top}/bin/atode").mode
            self.assertTrue(mode & stat.S_IXUSR)

        members = read_ar(deb.read_bytes())
        self.assertEqual(list(members), ["debian-binary", "control.tar.gz", "data.tar.gz"])
        self.assertEqual(members["debian-binary"], b"2.0\n")
        with tarfile.open(fileobj=io.BytesIO(members["control.tar.gz"])) as control:
            text = control.extractfile("./control").read().decode()
        self.assertIn("Package: atode-desktop\n", text)
        self.assertIn(f"Version: {VERSION}\n", text)
        self.assertIn("Architecture: amd64\n", text)
        depends = next(line for line in text.splitlines() if line.startswith("Depends:"))
        self.assertIn("libgtk-3-0", depends)
        self.assertIn("libsecret-tools", depends)
        # Flutter opens libEGL.so.1 and libGLESv2.so.2 at start; GTK does
        # not pull them in.
        self.assertIn("libegl1", depends)
        self.assertIn("libgles2", depends)
        self.assertTrue(text.endswith("\n"))
        with tarfile.open(fileobj=io.BytesIO(members["data.tar.gz"])) as data:
            names = data.getnames()
            self.assertIn("./opt/atode-desktop/atode-desktop", names)
            self.assertIn("./opt/atode-desktop/bin/atode", names)
            self.assertIn("./opt/atode-desktop/lib/libapp.so", names)
            # GH59-AC2: GTK takes the window class from the program name,
            # which the runner sets to the application ID.
            entry = data.extractfile("./usr/share/applications/atode-desktop.desktop").read().decode()
            cmake = (Path(__file__).resolve().parent.parent / "apps/desktop/linux/CMakeLists.txt").read_text()
            self.assertTrue('set(APPLICATION_ID "com.nakamadevs.atode.desktop")' in cmake,
                            "apps/desktop/linux/CMakeLists.txt has another APPLICATION_ID")
            self.assertIn("StartupWMClass=com.nakamadevs.atode.desktop\n", entry)
            link = data.getmember("./usr/bin/atode-desktop")
            self.assertTrue(link.issym())
            self.assertEqual(link.linkname, "/opt/atode-desktop/atode-desktop")
            entry = data.extractfile("./usr/share/applications/atode-desktop.desktop").read().decode()
            self.assertIn("Exec=/opt/atode-desktop/atode-desktop\n", entry)
            self.assertIn("Icon=atode-desktop\n", entry)
            self.assertIn("./usr/share/icons/hicolor/128x128/apps/atode-desktop.png", names)
            for member in data.getmembers():
                self.assertEqual((member.uid, member.gid), (0, 0), member.name)
            self.assertTrue(data.getmember("./opt/atode-desktop/bin/atode").mode & stat.S_IXOTH)

    def test_gh30_ac19_a_second_run_replaces_the_old_assets(self) -> None:
        executable(self.bundle / "bin" / "atode")
        self.out.mkdir()
        old = self.out / "atode-desktop_0.0.9_amd64.deb"
        old.write_bytes(b"old")
        keep = self.out / "notes.txt"
        keep.write_text("not ours")
        self.assertEqual(self.package().returncode, 0)
        self.assertFalse(old.exists())
        self.assertTrue(keep.exists())


class MacPackageTest(unittest.TestCase):
    def setUp(self) -> None:
        self.temp = Path(tempfile.mkdtemp())
        self.app = self.temp / "Atode.app"
        executable(self.app / "Contents" / "MacOS" / "Atode")

    def tearDown(self) -> None:
        subprocess.run(["rm", "-rf", str(self.temp)], check=True)

    def test_gh30_ac12_the_macos_app_needs_resources_bin_atode(self) -> None:
        result = run("check-macos", "--app", str(self.app))
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Contents/Resources/bin/atode", result.stderr)
        executable(self.app / "Contents" / "Resources" / "bin" / "atode")
        result = run("check-macos", "--app", str(self.app))
        self.assertEqual(result.returncode, 0, result.stderr)

    @unittest.skipUnless(sys.platform == "darwin", "hdiutil is on macOS only")
    def test_gh30_ac18_writes_the_dmg(self) -> None:
        executable(self.app / "Contents" / "Resources" / "bin" / "atode")
        out = self.temp / "out"
        result = run("macos", "--app", str(self.app), "--version", VERSION, "--out", str(out))
        self.assertEqual(result.returncode, 0, result.stderr)
        dmg = out / f"Atode-{VERSION}-macos-arm64.dmg"
        self.assertTrue(dmg.is_file())
        self.assertIn("unsigned", result.stdout)


if __name__ == "__main__":
    unittest.main()
