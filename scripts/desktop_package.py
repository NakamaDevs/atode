"""Package the built desktop app (issue #30, GH30-AC12, GH30-AC18, GH30-AC19).

    desktop_package.py linux --bundle <dir> --version <v> --icon <png> --out <dir>
        writes atode-desktop_<v>_amd64.deb, atode-desktop-<v>-linux-x64.tar.gz,
        and SHA256SUMS
    desktop_package.py check-macos --app <Atode.app>
        checks the bundle layout only
    desktop_package.py macos --app <Atode.app> --version <v> --out <dir>
        writes Atode-<v>-macos-arm64.dmg with hdiutil (macOS only)

scripts/desktop-build.sh builds the bundles and calls this script. It writes
the .deb itself (an `ar` archive of two tar files), so it needs no dpkg.
Every file in the .deb belongs to root. The macOS app is not signed with a
Developer ID: that is an owner step (docs/desktop.md).
"""

from __future__ import annotations

import argparse
import gzip
import hashlib
import io
import os
import stat
import subprocess
import sys
import tarfile
import tempfile
import time
from pathlib import Path

PACKAGE = "atode-desktop"
INSTALL_DIR = f"/opt/{PACKAGE}"
# GTK 3 is libgtk-3-0t64 on Ubuntu 24.04 and libgtk-3-0 before it. The
# token vault runs secret-tool (GH30-AC5).
# Flutter opens libEGL.so.1 and libGLESv2.so.2 when it starts (the
# GH30-AC19 install check found them missing).
DEPENDS = "libgtk-3-0t64 | libgtk-3-0, libegl1, libgles2, libsecret-tools"


class PackageError(Exception):
    pass


def check_binary(path: Path, shown: str) -> None:
    if not path.is_file() or not os.access(path, os.X_OK):
        raise PackageError(f"The bundle has no executable {shown}.")


def tar_info(name: str, mode: int, size: int = 0, kind: bytes = tarfile.REGTYPE) -> tarfile.TarInfo:
    info = tarfile.TarInfo(name)
    info.mode = mode
    info.size = size
    info.type = kind
    info.uid = info.gid = 0
    info.uname = info.gname = "root"
    info.mtime = int(time.time())
    return info


def add_tree(archive: tarfile.TarFile, source: Path, prefix: str) -> None:
    """Adds [source] under [prefix], owned by root, in a stable order."""
    archive.addfile(tar_info(prefix, 0o755, kind=tarfile.DIRTYPE))
    for path in sorted(source.rglob("*")):
        name = f"{prefix}/{path.relative_to(source).as_posix()}"
        if path.is_symlink():
            info = tar_info(name, 0o777, kind=tarfile.SYMTYPE)
            info.linkname = os.readlink(path)
            archive.addfile(info)
        elif path.is_dir():
            archive.addfile(tar_info(name, 0o755, kind=tarfile.DIRTYPE))
        else:
            mode = 0o755 if path.stat().st_mode & stat.S_IXUSR else 0o644
            with path.open("rb") as handle:
                archive.addfile(tar_info(name, mode, path.stat().st_size), handle)


def add_bytes(archive: tarfile.TarFile, name: str, data: bytes, mode: int = 0o644) -> None:
    archive.addfile(tar_info(name, mode, len(data)), io.BytesIO(data))


def add_dirs(archive: tarfile.TarFile, *names: str) -> None:
    for name in names:
        archive.addfile(tar_info(name, 0o755, kind=tarfile.DIRTYPE))


def tar_gz(build) -> bytes:
    buffer = io.BytesIO()
    with gzip.GzipFile(fileobj=buffer, mode="wb", mtime=0) as zipped:
        with tarfile.open(fileobj=zipped, mode="w", format=tarfile.GNU_FORMAT) as archive:
            build(archive)
    return buffer.getvalue()


def ar(members: list[tuple[str, bytes]]) -> bytes:
    out = bytearray(b"!<arch>\n")
    for name, data in members:
        header = (
            f"{name:<16}{int(time.time()):<12}{0:<6}{0:<6}{'100644':<8}{len(data):<10}`\n"
        ).encode()
        assert len(header) == 60
        out += header + data
        if len(data) % 2:
            out += b"\n"
    return bytes(out)


def installed_size_kib(bundle: Path) -> int:
    total = sum(path.stat().st_size for path in bundle.rglob("*") if path.is_file() and not path.is_symlink())
    return (total + 1023) // 1024


def desktop_entry() -> bytes:
    return (
        "[Desktop Entry]\n"
        "Type=Application\n"
        "Name=Atode\n"
        "Comment=Read and save links\n"
        f"Exec={INSTALL_DIR}/{PACKAGE}\n"
        f"Icon={PACKAGE}\n"
        "Terminal=false\n"
        "Categories=Network;Utility;\n"
        "StartupWMClass=com.nakamadevs.atode.desktop\n"
    ).encode()


def control(version: str, bundle: Path) -> bytes:
    return (
        f"Package: {PACKAGE}\n"
        f"Version: {version}\n"
        "Section: web\n"
        "Priority: optional\n"
        "Architecture: amd64\n"
        f"Depends: {DEPENDS}\n"
        f"Installed-Size: {installed_size_kib(bundle)}\n"
        "Maintainer: NakamaDevs <noreply@nakamadevs.com>\n"
        "Homepage: https://github.com/NakamaDevs/atode\n"
        "Description: Atode desktop app\n"
        " Read and manage your saved Atode links, offline too. The package\n"
        " holds the atode command-line binary for the local MCP server.\n"
    ).encode()


def write_sums(out: Path, files: list[Path]) -> None:
    lines = [f"{hashlib.sha256(path.read_bytes()).hexdigest()}  {path.name}\n" for path in files]
    (out / "SHA256SUMS").write_text("".join(lines))


def remove_old(out: Path, patterns: list[str]) -> None:
    for pattern in patterns:
        for path in out.glob(pattern):
            path.unlink()


def package_linux(bundle: Path, version: str, icon: Path, out: Path) -> list[Path]:
    check_binary(bundle / PACKAGE, PACKAGE)
    check_binary(bundle / "bin" / "atode", "bin/atode")
    if not icon.is_file():
        raise PackageError(f"There is no icon at {icon}.")
    out.mkdir(parents=True, exist_ok=True)
    remove_old(out, [f"{PACKAGE}_*_amd64.deb", f"{PACKAGE}-*-linux-x64.tar.gz", "SHA256SUMS"])

    tarball = out / f"{PACKAGE}-{version}-linux-x64.tar.gz"
    tarball.write_bytes(tar_gz(lambda archive: add_tree(archive, bundle, f"{PACKAGE}-{version}")))

    def data(archive: tarfile.TarFile) -> None:
        add_dirs(archive, ".", "./opt")
        add_tree(archive, bundle, f".{INSTALL_DIR}")
        add_dirs(archive, "./usr", "./usr/bin")
        link = tar_info(f"./usr/bin/{PACKAGE}", 0o777, kind=tarfile.SYMTYPE)
        link.linkname = f"{INSTALL_DIR}/{PACKAGE}"
        archive.addfile(link)
        add_dirs(
            archive,
            "./usr/share",
            "./usr/share/applications",
            "./usr/share/icons",
            "./usr/share/icons/hicolor",
            "./usr/share/icons/hicolor/128x128",
            "./usr/share/icons/hicolor/128x128/apps",
        )
        add_bytes(archive, f"./usr/share/applications/{PACKAGE}.desktop", desktop_entry())
        add_bytes(archive, f"./usr/share/icons/hicolor/128x128/apps/{PACKAGE}.png", icon.read_bytes())

    def control_tar(archive: tarfile.TarFile) -> None:
        add_dirs(archive, ".")
        add_bytes(archive, "./control", control(version, bundle))

    deb = out / f"{PACKAGE}_{version}_amd64.deb"
    deb.write_bytes(
        ar(
            [
                ("debian-binary", b"2.0\n"),
                ("control.tar.gz", tar_gz(control_tar)),
                ("data.tar.gz", tar_gz(data)),
            ]
        )
    )
    write_sums(out, [deb, tarball])
    return [deb, tarball]


def check_macos(app: Path) -> None:
    check_binary(app / "Contents" / "MacOS" / app.stem, f"Contents/MacOS/{app.stem}")
    check_binary(app / "Contents" / "Resources" / "bin" / "atode", "Contents/Resources/bin/atode")


def package_macos(app: Path, version: str, out: Path) -> Path:
    check_macos(app)
    out.mkdir(parents=True, exist_ok=True)
    remove_old(out, ["Atode-*-macos-arm64.dmg"])
    dmg = out / f"Atode-{version}-macos-arm64.dmg"
    with tempfile.TemporaryDirectory() as work:
        stage = Path(work) / "Atode"
        stage.mkdir()
        # ditto keeps the bundle as it is, with its signature.
        subprocess.run(["ditto", str(app), str(stage / app.name)], check=True)
        (stage / "Applications").symlink_to("/Applications")
        subprocess.run(
            ["hdiutil", "create", "-quiet", "-volname", "Atode", "-srcfolder", str(stage),
             "-ov", "-format", "UDZO", str(dmg)],
            check=True,
        )
    return dmg


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    sub = parser.add_subparsers(dest="command", required=True)
    linux = sub.add_parser("linux")
    linux.add_argument("--bundle", type=Path, required=True)
    linux.add_argument("--version", required=True)
    linux.add_argument("--icon", type=Path, required=True)
    linux.add_argument("--out", type=Path, required=True)
    check = sub.add_parser("check-macos")
    check.add_argument("--app", type=Path, required=True)
    macos = sub.add_parser("macos")
    macos.add_argument("--app", type=Path, required=True)
    macos.add_argument("--version", required=True)
    macos.add_argument("--out", type=Path, required=True)
    args = parser.parse_args(argv)
    try:
        if args.command == "linux":
            for path in package_linux(args.bundle, args.version, args.icon, args.out):
                print(f"Wrote {path}")
        elif args.command == "check-macos":
            check_macos(args.app)
            print(f"{args.app} has Contents/Resources/bin/atode.")
        else:
            dmg = package_macos(args.app, args.version, args.out)
            print(f"Wrote {dmg}. The app is unsigned: it has no Developer ID signature and is not notarized.")
    except PackageError as error:
        print(f"desktop_package.py: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
