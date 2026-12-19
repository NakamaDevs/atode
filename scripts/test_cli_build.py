"""Tests for scripts/cli-build.sh (GH34-AC2).

They run the script with a fake `dart`, so they compile nothing.
"""

from __future__ import annotations

import os
import platform
import shutil
import stat
import subprocess
import tarfile
import tempfile
import tomllib
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

# Writes a shell script as the "binary". It prints the version it was built
# with, and records each compile call.
FAKE_DART = """#!/bin/sh
echo "$*" >>"$FAKE_DART_LOG"
out=
while [ $# -gt 0 ]; do
  case $1 in
    --output) out=$2; shift ;;
  esac
  shift
done
printf '#!/bin/sh\\necho "atode %s"\\n' "$FAKE_VERSION" >"$out"
chmod +x "$out"
"""


def pubspec_version() -> str:
    for line in (ROOT / "packages/atode_cli/pubspec.yaml").read_text(encoding="utf-8").splitlines():
        if line.startswith("version:"):
            return line.split(":", 1)[1].strip()
    raise AssertionError("no version")


class CliBuildTest(unittest.TestCase):
    def run_build(
        self,
        fake_version: str,
        old_files: tuple[str, ...] = (),
        arguments: tuple[str, ...] = (),
        host: tuple[str, str] | None = None,
        packages: bool = True,
    ) -> tuple[subprocess.CompletedProcess[str], Path, list[str]]:
        temp = Path(self.enterContext(tempfile.TemporaryDirectory()))
        for name in old_files:
            (temp / "out").mkdir(exist_ok=True)
            (temp / "out" / name).write_text("old", encoding="utf-8")
        bin_dir = temp / "bin"
        bin_dir.mkdir()
        dart = bin_dir / "dart"
        dart.write_text(FAKE_DART, encoding="utf-8")
        dart.chmod(dart.stat().st_mode | stat.S_IXUSR)
        if host is not None:
            # A fake `uname`, so the test runs the same on every system.
            uname = bin_dir / "uname"
            uname.write_text(
                f'#!/bin/sh\ncase $1 in -s) echo "{host[0]}" ;; -m) echo "{host[1]}" ;; esac\n', encoding="utf-8"
            )
            uname.chmod(uname.stat().st_mode | stat.S_IXUSR)
        out = temp / "out"
        log = temp / "dart.log"
        # Leave out every GIT_* variable, so a hook's git state never
        # reaches the script's `git rev-parse`.
        env = {key: value for key, value in os.environ.items() if not key.startswith("GIT_")}
        env.update(
            PATH=f"{bin_dir}{os.pathsep}{env['PATH']}",
            ATODE_CLI_OUT=str(out),
            FAKE_DART_LOG=str(log),
            FAKE_VERSION=fake_version,
        )
        # Its own repository, so the test does not need the packages of this
        # checkout.
        repo = temp / "repo"
        for name in ("scripts/cli-build.sh", "scripts/dart-packages-check.sh", "packages/atode_cli/pubspec.yaml"):
            (repo / name).parent.mkdir(parents=True, exist_ok=True)
            shutil.copy(ROOT / name, repo / name)
        if packages:
            (repo / ".dart_tool").mkdir()
            (repo / ".dart_tool" / "package_config.json").write_text("{}\n", encoding="utf-8")
        subprocess.run(["git", "init", "-q", str(repo)], check=True, env=env)
        result = subprocess.run(
            ["sh", str(repo / "scripts" / "cli-build.sh"), *arguments], cwd=repo, env=env, capture_output=True, text=True, check=False, timeout=120
        )
        calls = log.read_text(encoding="utf-8").splitlines() if log.exists() else []
        return result, out, calls

    def test_gh34_ac2_writes_the_linux_archives_and_the_sums(self) -> None:
        version = pubspec_version()
        result, out, calls = self.run_build(version)
        self.assertEqual(result.returncode, 0, result.stderr)
        archives = [f"atode-cli-{version}-linux-{arch}.tar.gz" for arch in ("arm64", "x64")]
        for archive in archives:
            with tarfile.open(out / archive) as tar:
                members = tar.getmembers()
                self.assertEqual([member.name for member in members], ["atode"])
                self.assertTrue(members[0].mode & stat.S_IXUSR)
        sums = (out / "SHA256SUMS").read_text(encoding="utf-8").splitlines()
        self.assertEqual(sorted(line.split()[-1].lstrip("*") for line in sums), archives)
        for line in sums:
            self.assertRegex(line.split()[0], r"^[0-9a-f]{64}$")
        linux = [call for call in calls if "--target-os linux" in call]
        self.assertEqual(len(linux), 2)
        self.assertTrue(any("--target-arch x64" in call for call in linux))
        self.assertTrue(any("--target-arch arm64" in call for call in linux))
        for call in calls:
            self.assertTrue(call.startswith("compile exe "), call)
            self.assertTrue(call.endswith("packages/atode_cli/bin/atode.dart"), call)

    def test_a_worktree_with_no_resolved_packages_is_refused(self) -> None:
        old = "atode-cli-0.0.1-linux-x64.tar.gz"
        result, out, calls = self.run_build(f"atode {pubspec_version()}", (old,), packages=False)
        self.assertEqual(result.returncode, 1)
        self.assertIn("mise run dart:get", result.stderr)
        self.assertEqual(calls, [])
        self.assertTrue((out / old).exists())

    def test_gh34_ac2_removes_old_archives_and_no_other_file(self) -> None:
        old_archive = "atode-cli-0.0.1-linux-x64.tar.gz"
        result, out, _ = self.run_build(pubspec_version(), old_files=(old_archive, "notes.txt"))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertFalse((out / old_archive).exists())
        self.assertNotIn(old_archive, (out / "SHA256SUMS").read_text(encoding="utf-8"))
        self.assertEqual((out / "notes.txt").read_text(encoding="utf-8"), "old")

    def test_gh34_ac2_the_mac_binary_is_local_and_not_an_asset(self) -> None:
        result, out, calls = self.run_build(pubspec_version())
        self.assertEqual(result.returncode, 0, result.stderr)
        on_apple_silicon = platform.system() == "Darwin" and platform.machine() == "arm64"
        self.assertEqual((out / "atode-macos-arm64").exists(), on_apple_silicon)
        self.assertEqual(len(calls), 3 if on_apple_silicon else 2)
        releases = tomllib.loads((ROOT / "releases.toml").read_text(encoding="utf-8"))
        cli = releases["components"]["cli"]
        self.assertEqual(cli["build"], "cli:build")
        self.assertEqual(cli["assets"], ["build/cli/atode-cli-*-linux-*.tar.gz", "build/cli/SHA256SUMS"])
        self.assertFalse(any("macos" in pattern for pattern in cli["assets"]))

    def test_gh50_ac1_macos_writes_one_archive_with_one_executable(self) -> None:
        version = pubspec_version()
        result, out, calls = self.run_build(
            version, old_files=("atode-cli-0.0.1-macos-arm64.tar.gz", "SHA256SUMS"), arguments=("macos",),
            host=("Darwin", "arm64"),
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        archive = f"atode-cli-{version}-macos-arm64.tar.gz"
        # The Linux build owns SHA256SUMS, so the macOS build leaves it.
        self.assertEqual(sorted(p.name for p in out.iterdir()), ["SHA256SUMS", archive])
        self.assertEqual((out / "SHA256SUMS").read_text(encoding="utf-8"), "old")
        with tarfile.open(out / archive) as tar:
            members = tar.getmembers()
            self.assertEqual([member.name for member in members], ["atode"])
            self.assertTrue(members[0].mode & stat.S_IXUSR)
        self.assertEqual(len(calls), 1)
        self.assertNotIn("--target-os", calls[0])
        self.assertTrue(calls[0].endswith("packages/atode_cli/bin/atode.dart"), calls[0])

    def test_gh50_ac1_macos_fails_on_another_system_and_writes_nothing(self) -> None:
        for host in (("Linux", "x86_64"), ("Darwin", "x86_64")):
            with self.subTest(host):
                result, out, calls = self.run_build(pubspec_version(), arguments=("macos",), host=host)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("needs an Apple Silicon Mac", result.stderr)
                self.assertEqual(calls, [])
                self.assertFalse(out.exists() and any(out.iterdir()))

    def test_gh50_ac1_macos_fails_when_the_binary_prints_another_version(self) -> None:
        result, out, _ = self.run_build("9.9.9", arguments=("macos",), host=("Darwin", "arm64"))
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("not 'atode " + pubspec_version() + "'", result.stderr)
        self.assertEqual([p.name for p in out.iterdir()], [])

    def test_gh50_ac1_an_unknown_argument_fails(self) -> None:
        result, _, calls = self.run_build(pubspec_version(), arguments=("windows",))
        self.assertEqual(result.returncode, 2)
        self.assertEqual(calls, [])

    def test_gh50_ac1_the_mise_task_is_thin(self) -> None:
        mise = tomllib.loads((ROOT / "mise.toml").read_text(encoding="utf-8"))
        self.assertEqual(mise["tasks"]["cli:build:macos"]["run"], "scripts/cli-build.sh macos")

    def test_gh34_ac2_fails_when_the_binary_prints_another_version(self) -> None:
        result, _, _ = self.run_build("9.9.9")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("not 'atode " + pubspec_version() + "'", result.stderr)

    def test_gh34_ac2_the_mise_task_is_thin(self) -> None:
        mise = tomllib.loads((ROOT / "mise.toml").read_text(encoding="utf-8"))
        self.assertEqual(mise["tasks"]["cli:build"]["run"], "scripts/cli-build.sh")


if __name__ == "__main__":
    unittest.main()
