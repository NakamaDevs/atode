"""Tests for scripts/release.py (issue #15). Run with `mise run scripts:test`.

The Git tests run in temporary repositories with a clean environment: no
GIT_* variable from a calling hook, a temporary HOME, and no system config.
"""

from __future__ import annotations

import glob
import io
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import tomllib
import unittest
import zipfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import release  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent

# Fake secrets, made at test time so that no scanner sees them in the source.
FAKE_ATODE = "atode_" + "Q" * 43
FAKE_HEX = "ab" * 32

CHANGELOG = """# Changelog

All notable changes to this component are recorded here.

## [Unreleased]

- Add the second thing.
- Add the third thing.

## [0.1.0] - 2026-12-07

- First release.
"""


def clean_env(home: Path) -> dict[str, str]:
    env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
    env.update(
        HOME=str(home),
        GIT_CONFIG_NOSYSTEM="1",
        GIT_AUTHOR_NAME="Test",
        GIT_AUTHOR_EMAIL="test@example.invalid",
        GIT_COMMITTER_NAME="Test",
        GIT_COMMITTER_EMAIL="test@example.invalid",
    )
    return env


class Repo:
    """A temporary repository with one component, `app`, and a bare remote."""

    def __init__(self) -> None:
        self.tmp = Path(tempfile.mkdtemp())
        self.env = clean_env(self.tmp)
        self.remote = self.tmp / "remote.git"
        self.path = self.tmp / "work"
        self.git_at(self.tmp, "init", "--quiet", "--bare", "--initial-branch=main", str(self.remote))
        self.git_at(self.tmp, "init", "--quiet", "--initial-branch=main", str(self.path))
        self.git("config", "commit.gpgsign", "false")
        self.git("config", "tag.gpgsign", "false")
        self.git("remote", "add", "origin", str(self.remote))
        self.write(
            "releases.toml",
            """[components.app]
title = "Test app"
directory = "app"
version_files = ["app/pubspec.yaml", "app/manifest.json"]
tag_prefix = "app-v"
watch = ["app", "lib"]
""",
        )
        self.write("app/pubspec.yaml", "name: app\nversion: 0.2.0\n")
        self.write("app/manifest.json", '{"version": "0.2.0"}\n')
        self.write("app/main.txt", "one\n")
        self.write("lib/core.txt", "core\n")
        self.write("app/CHANGELOG.md", CHANGELOG)
        self.commit("first")
        self.git("tag", "app-v0.1.0")
        self.git("push", "--quiet", "origin", "main", "app-v0.1.0")

    def close(self) -> None:
        shutil.rmtree(self.tmp, ignore_errors=True)

    def git_at(self, cwd: Path, *args: str) -> str:
        return subprocess.run(
            ["git", *args], cwd=cwd, env=self.env, check=True, capture_output=True, text=True
        ).stdout.strip()

    def git(self, *args: str) -> str:
        return self.git_at(self.path, *args)

    def write(self, name: str, text: str) -> None:
        path = self.path / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")

    def commit(self, message: str) -> str:
        self.git("add", "-A")
        self.git("commit", "--quiet", "--no-gpg-sign", "-m", message)
        return self.git("rev-parse", "HEAD")

    def evidence(self, tag: str = "app-v0.2.0") -> Path:
        folder = self.path / "evidence" / tag
        folder.mkdir(parents=True, exist_ok=True)
        (folder / "NOTES.md").write_text("## Evidence\n\nAll checks passed.\n", encoding="utf-8")
        (folder / "smoke-output.txt").write_text("ok\n", encoding="utf-8")
        return folder


class RepoTest(unittest.TestCase):
    def setUp(self) -> None:
        self.repo = Repo()
        self.addCleanup(self.repo.close)

    def run_release(self, *args: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [sys.executable, str(ROOT / "scripts" / "release.py"), *args],
            cwd=self.repo.path,
            env=self.repo.env,
            capture_output=True,
            text=True,
        )


class ExtensionReleaseTaskTest(unittest.TestCase):
    """GH84-AC2: the release build of the extension makes both ZIPs."""

    def test_GH84_AC2_the_release_task_builds_the_github_zip_then_the_store_zip(self) -> None:
        tasks = tomllib.loads((ROOT / "mise.toml").read_text(encoding="utf-8"))["tasks"]
        task = tasks["extension:release"]
        self.assertEqual(task["depends"], ["extension:zip"])
        self.assertEqual(task["run"], "python scripts/extension_store.py zip --github-zip")

    def test_GH84_AC2_the_github_zip_glob_does_not_take_the_store_zip(self) -> None:
        # A second copy of the Store ZIP would be a duplicate release file.
        self.assertEqual(
            sorted(Path(p).name for p in glob.glob("build/atode-chrome-extension-*.zip", root_dir=self._layout())),
            ["atode-chrome-extension-0.1.0.zip"],
        )

    def _layout(self) -> str:
        tmp = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, tmp)
        (Path(tmp) / "build" / "store").mkdir(parents=True)
        (Path(tmp) / "build" / "atode-chrome-extension-0.1.0.zip").write_bytes(b"z")
        (Path(tmp) / "build" / "store" / "atode-chrome-extension-0.1.0-store.zip").write_bytes(b"z")
        return tmp


class ComponentsTest(unittest.TestCase):
    def test_rel_ac1_components_list_their_files_and_runtime_packages(self) -> None:
        components = release.load_components(ROOT)
        ext = components["chrome-extension"]
        self.assertEqual(ext.directory, "apps/chrome_extension")
        self.assertEqual(
            ext.version_files,
            [
                "apps/chrome_extension/pubspec.yaml",
                "apps/chrome_extension/web/manifest.json",
                "apps/chrome_extension/lib/src/version.dart",
            ],
        )
        self.assertEqual(ext.tag_prefix, "chrome-extension-v")
        # GH84-AC2: the release ships the unpacked ZIP, the Store ZIP, and
        # one SHA256SUMS that lists both.
        self.assertEqual(ext.build, "extension:release")
        self.assertEqual(
            ext.assets,
            [
                "build/atode-chrome-extension-*.zip",
                "build/store/atode-chrome-extension-*-store.zip",
                "build/store/SHA256SUMS",
            ],
        )
        server = components["server"]
        self.assertEqual(server.version_files, ["packages/atode_server/pubspec.yaml"])
        self.assertEqual(server.tag_prefix, "server-v")
        self.assertIn("deploy", server.watch)
        for name, component in components.items():
            self.assertTrue(component.title, name)
            self.assertIn(component.directory, component.watch, name)
            pubspec = ROOT / component.directory / "pubspec.yaml"
            if not pubspec.exists():
                continue
            for package in release.runtime_workspace_packages(ROOT, pubspec):
                with self.subTest(component=name, package=package):
                    self.assertIn(package, component.watch)

    def test_rel_ac1_runtime_packages_skip_dev_dependencies(self) -> None:
        tmp = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, tmp)
        for name in ("atode_core", "atode_sync_testing"):
            (tmp / "packages" / name).mkdir(parents=True)
        pubspec = tmp / "pubspec.yaml"
        pubspec.write_text(
            "name: x\ndependencies:\n  atode_core: any\n  jaspr: 0.23.5\n"
            "dev_dependencies:\n  atode_sync_testing: any\n",
            encoding="utf-8",
        )
        self.assertEqual(release.runtime_workspace_packages(tmp, pubspec), ["packages/atode_core"])


class ChangelogTest(unittest.TestCase):
    def test_rel_ac2_every_component_has_a_changelog_with_its_past_releases(self) -> None:
        past = {"chrome-extension": ["0.3.0", "0.2.0", "0.1.0"], "server": ["0.2.0", "0.1.0"]}
        dates = {
            ("chrome-extension", "0.1.0"): "2026-12-07",
            ("chrome-extension", "0.2.0"): "2026-12-07",
            ("chrome-extension", "0.3.0"): "2026-12-07",
            ("server", "0.1.0"): "2026-12-07",
            ("server", "0.2.0"): "2026-12-08",
        }
        for name, component in release.load_components(ROOT).items():
            with self.subTest(component=name):
                text = (ROOT / component.directory / "CHANGELOG.md").read_text(encoding="utf-8")
                self.assertEqual(release.changelog_errors(text), [])
                sections = release.parse_changelog(text)
                self.assertEqual(sections[0].version, "Unreleased")
                versions = [s.version for s in sections[1:]]
                for version in past.get(name, []):
                    self.assertIn(version, versions)
                    section = next(s for s in sections if s.version == version)
                    self.assertEqual(section.date, dates[(name, version)])
                    self.assertTrue(section.entries, f"{name} {version} has no entry")

    def test_rel_ac4_changelog_format_errors(self) -> None:
        self.assertEqual(release.changelog_errors(CHANGELOG), [])
        no_unreleased = CHANGELOG.replace("## [Unreleased]\n", "")
        self.assertTrue(release.changelog_errors(no_unreleased))
        older_first = CHANGELOG + "\n## [0.3.0] - 2026-12-08\n\n- Later.\n"
        self.assertTrue(any("newest first" in e for e in release.changelog_errors(older_first)))
        twice = CHANGELOG + "\n## [0.1.0] - 2026-12-01\n\n- Again.\n"
        self.assertTrue(any("twice" in e for e in release.changelog_errors(twice)))
        bad_heading = CHANGELOG.replace("## [0.1.0] - 2026-12-07", "## 0.1.0")
        self.assertTrue(release.changelog_errors(bad_heading))
        no_date = CHANGELOG.replace("## [0.1.0] - 2026-12-07", "## [0.1.0]")
        self.assertTrue(any("YYYY-MM-DD" in e for e in release.changelog_errors(no_date)))
        prose = CHANGELOG.replace("- Add the second thing.\n", "plain prose\n- Add the second thing.\n")
        self.assertTrue(any("only `- ` entries" in e for e in release.changelog_errors(prose)))

    def test_rel_ac10_apply_release_moves_unreleased_entries(self) -> None:
        entries = release.unreleased_entries(CHANGELOG)
        self.assertEqual(entries, ["- Add the second thing.", "- Add the third thing."])
        moved = release.apply_release(CHANGELOG, "0.2.0", "2026-12-08", entries)
        self.assertEqual(release.changelog_errors(moved), [])
        sections = release.parse_changelog(moved)
        self.assertEqual([s.version for s in sections], ["Unreleased", "0.2.0", "0.1.0"])
        self.assertEqual(sections[0].entries, [])
        self.assertEqual(sections[1].date, "2026-12-08")
        self.assertEqual(sections[1].entries, entries)

    def test_rel_ac11_apply_release_keeps_a_newer_entry(self) -> None:
        released = release.unreleased_entries(CHANGELOG)
        newer = CHANGELOG.replace("- Add the third thing.\n", "- Add the third thing.\n- Add a newer thing.\n")
        moved = release.apply_release(newer, "0.2.0", "2026-12-08", released)
        sections = release.parse_changelog(moved)
        self.assertEqual(sections[0].entries, ["- Add a newer thing."])
        self.assertEqual(sections[1].entries, released)

    def test_rel_ac11_apply_release_refuses_a_missing_entry(self) -> None:
        released = release.unreleased_entries(CHANGELOG)
        edited = CHANGELOG.replace("- Add the third thing.", "- Add the 3rd thing.")
        with self.assertRaises(release.ReleaseError):
            release.apply_release(edited, "0.2.0", "2026-12-08", released)


GROUPED = """# Changelog

## [Unreleased]

### Added

- Add a limit.
- Add a score.

### Fixed

- Fix the log.

## [0.1.0] - 2026-12-07

### Added

- First release.
"""


class SubsectionTest(unittest.TestCase):
    def test_rel_ac4_keep_a_changelog_subsections_are_allowed(self) -> None:
        self.assertEqual(release.changelog_errors(GROUPED), [])
        self.assertEqual(
            release.unreleased_entries(GROUPED), ["- Add a limit.", "- Add a score.", "- Fix the log."]
        )
        bad = GROUPED.replace("### Fixed", "### Misc")
        self.assertTrue(any("Misc" in e for e in release.changelog_errors(bad)))

    def test_rel_ac10_apply_release_keeps_the_subsections(self) -> None:
        released = release.unreleased_entries(GROUPED)
        moved = release.apply_release(GROUPED, "0.2.0", "2026-12-08", released)
        self.assertEqual(release.changelog_errors(moved), [])
        self.assertIn(
            "## [Unreleased]\n\n## [0.2.0] - 2026-12-08\n\n### Added\n\n- Add a limit.\n- Add a score.\n\n"
            "### Fixed\n\n- Fix the log.\n\n## [0.1.0]",
            moved,
        )

    def test_rel_ac11_a_newer_entry_stays_in_its_subsection(self) -> None:
        released = release.unreleased_entries(GROUPED)
        newer = GROUPED.replace("- Fix the log.\n", "- Fix the log.\n- Fix the newer thing.\n")
        moved = release.apply_release(newer, "0.2.0", "2026-12-08", released)
        self.assertIn("## [Unreleased]\n\n### Fixed\n\n- Fix the newer thing.\n\n## [0.2.0]", moved)

    def test_rel_ac10_section_markdown_has_the_subsections(self) -> None:
        moved = release.apply_release(GROUPED, "0.2.0", "2026-12-08", release.unreleased_entries(GROUPED))
        body = release.section_markdown(moved, "0.2.0")
        self.assertTrue(body.startswith("### Added\n\n- Add a limit."), body)
        self.assertIn("### Fixed\n\n- Fix the log.", body)


class UnreleasedCheckTest(RepoTest):
    def test_rel_ac3_a_change_since_the_tag_needs_an_entry(self) -> None:
        self.repo.write("app/CHANGELOG.md", CHANGELOG.replace("- Add the second thing.\n- Add the third thing.\n", ""))
        self.repo.write("app/main.txt", "two\n")
        self.repo.commit("change app")
        errors = release.unreleased_errors(self.repo.path, env=self.repo.env)
        self.assertEqual(len(errors), 1)
        self.assertIn("app", errors[0])

    def test_rel_ac3_a_change_in_a_watched_package_needs_an_entry(self) -> None:
        self.repo.write("app/CHANGELOG.md", CHANGELOG.replace("- Add the second thing.\n- Add the third thing.\n", ""))
        self.repo.commit("empty unreleased")
        self.repo.write("lib/core.txt", "core two\n")
        self.repo.commit("change lib")
        self.assertTrue(release.unreleased_errors(self.repo.path, env=self.repo.env))

    def test_rel_ac3_only_a_changelog_change_needs_no_entry(self) -> None:
        self.repo.write("app/CHANGELOG.md", CHANGELOG.replace("- Add the second thing.\n- Add the third thing.\n", ""))
        self.repo.commit("empty unreleased")
        self.assertEqual(release.unreleased_errors(self.repo.path, env=self.repo.env), [])

    def test_rel_ac3_an_entry_satisfies_the_check(self) -> None:
        self.repo.write("app/main.txt", "two\n")
        self.repo.commit("change app")
        self.assertEqual(release.unreleased_errors(self.repo.path, env=self.repo.env), [])

    def test_rel_ac3_a_component_without_a_tag_needs_an_entry(self) -> None:
        self.repo.git("tag", "-d", "app-v0.1.0")
        self.repo.write("app/CHANGELOG.md", CHANGELOG.replace("- Add the second thing.\n- Add the third thing.\n", ""))
        self.repo.commit("empty unreleased")
        self.assertTrue(release.unreleased_errors(self.repo.path, env=self.repo.env))

    def test_rel_ac3_a_missing_local_tag_asks_for_a_tag_fetch(self) -> None:
        released = CHANGELOG.replace("## [Unreleased]\n\n- Add the second thing.\n- Add the third thing.\n",
                                     "## [Unreleased]\n\n## [0.2.0] - 2026-12-08\n\n- Add the second thing.\n")
        self.repo.write("app/CHANGELOG.md", released)
        self.repo.write("app/main.txt", "two\n")
        self.repo.commit("released elsewhere")
        errors = release.unreleased_errors(self.repo.path, env=self.repo.env)
        self.assertEqual(len(errors), 1)
        self.assertIn("app-v0.2.0", errors[0])
        self.assertIn("git fetch --tags", errors[0])

    def test_rel_ac5_an_ignored_evidence_file_fails(self) -> None:
        self.repo.write(".gitignore", "*.zip\n")
        folder = self.repo.evidence()
        (folder / "desktop.zip").write_bytes(b"PK\x05\x06" + b"\x00" * 18)
        self.repo.commit("evidence")
        errors = release.check(self.repo.path, env=self.repo.env)
        self.assertTrue(any("desktop.zip" in e and "ignored" in e for e in errors), errors)

    def test_rel_ac5_evidence_zips_are_not_ignored_here(self) -> None:
        result = subprocess.run(
            ["git", "check-ignore", "--quiet", "evidence/server-v9.9.9/desktop.zip"],
            cwd=ROOT, env=clean_env(Path(tempfile.gettempdir())), check=False,
        )
        self.assertEqual(result.returncode, 1)

    def test_rel_ac3_check_command_fails_and_names_the_component(self) -> None:
        self.repo.write("app/CHANGELOG.md", CHANGELOG.replace("- Add the second thing.\n- Add the third thing.\n", ""))
        self.repo.write("app/main.txt", "two\n")
        self.repo.commit("change app")
        result = self.run_release("check")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("app", result.stderr)


class EvidenceTest(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.tmp)
        self.folder = self.tmp / "app-v0.2.0"
        self.folder.mkdir()
        (self.folder / "NOTES.md").write_text("notes\n", encoding="utf-8")
        (self.folder / "e2e-output.txt").write_text("14 of 14 passed\n", encoding="utf-8")

    def test_rel_ac5_layout(self) -> None:
        self.assertEqual(release.evidence_errors(self.folder), [])
        (self.folder / "sub").mkdir()
        self.assertTrue(release.evidence_errors(self.folder))
        (self.folder / "sub").rmdir()
        (self.folder / "NOTES.md").unlink()
        self.assertTrue(release.evidence_errors(self.folder))

    def test_rel_ac5_notes_alone_is_not_evidence(self) -> None:
        (self.folder / "e2e-output.txt").unlink()
        self.assertTrue(release.evidence_errors(self.folder))

    def test_rel_ac5_size_limits(self) -> None:
        big = self.folder / "big.bin"
        with big.open("wb") as handle:
            handle.truncate(release.MAX_FILE_BYTES + 1)
        self.assertTrue(any("10 MiB" in e for e in release.evidence_errors(self.folder)))
        big.unlink()
        for index in range(3):
            with (self.folder / f"part{index}.bin").open("wb") as handle:
                handle.truncate(release.MAX_FILE_BYTES)
        self.assertTrue(any("25 MiB" in e for e in release.evidence_errors(self.folder)))

    def test_rel_ac6_findings(self) -> None:
        bad = {
            "atode token": f"token {FAKE_ATODE} here",
            "hex token": f"token={FAKE_HEX}",
            "authorization": "Authorization: Basic dXNlcjpwYXNz",
            "bearer": "curl -H 'x: Bearer abcdef123456'",
            "cookie": "Cookie: session=abc123",
            "set-cookie": "Set-Cookie: atode_session=abc; Path=/",
            "client secret": "client_secret=abcdef0123",
            "github secret": "SERVERPOD_PASSWORD_githubClientSecret=abcdef0123",
        }
        for label, line in bad.items():
            with self.subTest(label):
                self.assertTrue(release.scan_text("f.txt", line + "\n"), line)

    def test_rel_ac6_allowed_lines(self) -> None:
        good = [
            f"SHA-256 `{FAKE_HEX}`",
            f"Image digest sha256:{FAKE_HEX}",
            f"{FAKE_HEX}  atode-chrome-extension-0.3.0.zip",
            "Authorization: <redacted>",
            "Bearer <redacted>",
            "Cookie: <redacted>",
            "client_secret=<redacted>",
            "commit 97cf6634a1b2c3d4e5f60718293a4b5c6d7e8f90",
            "The token is not shown.",
            # A bearer value needs a digit, so prose passes (spec REL-AC6).
            "The token travels as a bearer authentication header.",
        ]
        for line in good:
            with self.subTest(line):
                self.assertEqual(release.scan_text("f.txt", line + "\n"), [])

    def test_rel_ac6_refuses_a_public_ip_address(self) -> None:
        # GH-31: the repository is public, so evidence must not name a real
        # client's address. Public resolvers stand in for one here.
        for line in (
            'LOG {"event":"rate_limited","ip":"8.8.8.8","scope":"ip"}',
            "resolves to 1.1.1.1; curl connects there",
            "client 2606:4700:4700::1111 was limited",
        ):
            with self.subTest(line):
                findings = release.scan_text("f.txt", line + "\n")
                self.assertEqual(findings, ["f.txt:1: holds a public IP address"])
                self.assertFalse(any("8.8.8.8" in f or "1.1.1.1" in f for f in findings))

    def test_rel_ac6_allows_local_and_example_ip_addresses(self) -> None:
        for line in (
            "Postgres is ready on 127.0.0.1:54390",
            "the Docker gateway 172.17.0.1 and the VM 10.42.0.42",
            "a forged X-Forwarded-For 203.0.113.66 and 192.0.2.1",
            "listen on ::1 and 0.0.0.0",
            "the client IP <client-ip> matched the caller",
            "Chrome 143.0.7499.40 and version 1.2.3",
            "at 17:45:24 and 2026-12-09T17:45:24Z",
        ):
            with self.subTest(line):
                self.assertEqual(release.scan_text("f.txt", line + "\n"), [])

    def test_rel_ac6_scans_text_inside_a_zip(self) -> None:
        buffer = io.BytesIO()
        with zipfile.ZipFile(buffer, "w") as archive:
            archive.writestr("log/steps.txt", f"token {FAKE_ATODE}\n")
            archive.writestr("shot.png", b"\x89PNG\r\n\x1a\n" + b"\x00" * 16)
        (self.folder / "desktop.zip").write_bytes(buffer.getvalue())
        errors = release.evidence_errors(self.folder)
        self.assertTrue(any("desktop.zip" in e and "steps.txt" in e for e in errors), errors)

    def test_rel_ac6_scans_latin1_utf16_and_gzip_text(self) -> None:
        line = f"token={FAKE_HEX}\n"
        (self.folder / "latin1.txt").write_bytes(line.encode() + b"caf\xe9\n")
        (self.folder / "utf16.txt").write_bytes(line.encode("utf-16"))
        import gzip
        (self.folder / "out.log.gz").write_bytes(gzip.compress(line.encode()))
        errors = release.evidence_errors(self.folder)
        for name in ("latin1.txt", "utf16.txt", "out.log.gz"):
            with self.subTest(name):
                self.assertTrue(any(name in e and "hex" in e for e in errors), errors)

    def test_rel_ac6_refuses_a_file_it_cannot_read(self) -> None:
        (self.folder / "blob.bin").write_bytes(b"\x00\x01\x02binary\xff")
        errors = release.evidence_errors(self.folder)
        self.assertTrue(any("blob.bin" in e and "cannot scan" in e for e in errors), errors)

    def test_rel_ac6_images_are_allowed_unscanned(self) -> None:
        (self.folder / "shot.png").write_bytes(b"\x89PNG\r\n\x1a\n" + b"\x00" * 16)
        self.assertEqual(release.evidence_errors(self.folder), [])

    def test_rel_ac6_findings_do_not_print_the_secret(self) -> None:
        (self.folder / "leak.txt").write_text(f"x {FAKE_ATODE}\n", encoding="utf-8")
        errors = release.evidence_errors(self.folder)
        self.assertTrue(errors)
        self.assertFalse(any(FAKE_ATODE in e for e in errors))

    def test_rel_ac6_the_committed_evidence_is_clean(self) -> None:
        root = ROOT / "evidence"
        if not root.exists():
            self.skipTest("no evidence committed yet")
        for folder in sorted(p for p in root.iterdir() if p.is_dir()):
            with self.subTest(folder.name):
                self.assertEqual(release.evidence_errors(folder), [])


class VersionFilesTest(RepoTest):
    """REL-AC23."""

    def test_rel_ac23_a_dart_constant_is_a_version(self) -> None:
        self.assertEqual(
            release.version_in("version.dart", "/// The version.\nconst mobileVersion = '0.7.2';\n"),
            "0.7.2",
        )
        self.assertIsNone(release.version_in("version.dart", "const other = 1;\n"))

    def test_rel_ac23_release_check_names_a_version_file_that_differs(self) -> None:
        self.assertEqual(release.check(self.repo.path, self.repo.env), [])
        self.repo.write("app/manifest.json", '{"version": "0.1.9"}\n')
        errors = release.check(self.repo.path, self.repo.env)
        self.assertIn(
            "app: app/manifest.json has version '0.1.9', but app/pubspec.yaml has '0.2.0'. Bump every version file.",
            errors,
        )

    def test_rel_ac23_a_dart_version_file_that_differs_stops_prepare(self) -> None:
        self.repo.write(
            "releases.toml",
            (self.repo.path / "releases.toml")
            .read_text(encoding="utf-8")
            .replace('"app/manifest.json"]', '"app/manifest.json", "app/lib/src/version.dart"]'),
        )
        self.repo.write("app/lib/src/version.dart", "const appVersion = '0.1.9';\n")
        self.repo.evidence()
        self.repo.commit("evidence")
        self.assertIn(
            "app/lib/src/version.dart has version '0.1.9', not '0.2.0'. Bump it in a commit first.",
            release.prepare(self.repo.path, "app", "0.2.0", "refs/heads/main", env=self.repo.env),
        )

    def test_rel_ac23_each_dart_version_constant_is_listed(self) -> None:
        for name, component in release.load_components(ROOT).items():
            constant = f"{component.directory}/lib/src/version.dart"
            if (ROOT / constant).exists():
                self.assertIn(constant, component.version_files, name)
                self.assertEqual(
                    release.read_version(ROOT / constant),
                    release.read_version(ROOT / component.version_files[0]),
                    name,
                )


class PrepareTest(RepoTest):
    def prepare(self, version: str = "0.2.0", component: str = "app", ref: str = "refs/heads/main") -> list[str]:
        return release.prepare(self.repo.path, component, version, ref, env=self.repo.env)

    def test_rel_ac8_a_good_release_passes(self) -> None:
        self.repo.evidence()
        self.repo.commit("evidence")
        self.assertEqual(self.prepare(), [])

    def test_rel_ac8_refusals(self) -> None:
        self.repo.evidence()
        self.repo.commit("evidence")
        cases = {
            "not main": dict(ref="refs/heads/feature"),
            "unknown component": dict(component="nope"),
            "bad version": dict(version="0.2"),
            "version mismatch": dict(version="0.2.1"),
            "tag exists": dict(version="0.1.0"),
        }
        for label, kwargs in cases.items():
            with self.subTest(label):
                self.assertTrue(self.prepare(**kwargs), label)

    def test_rel_ac8_an_existing_tag_alone_is_refused(self) -> None:
        self.repo.evidence()
        self.repo.commit("evidence")
        self.repo.git("tag", "app-v0.2.0")
        self.assertEqual(self.prepare(), ["tag app-v0.2.0 exists."])

    def test_rel_ac8_manifest_mismatch(self) -> None:
        self.repo.evidence()
        self.repo.write("app/manifest.json", '{"version": "0.1.9"}\n')
        self.repo.commit("bad manifest")
        self.assertTrue(any("manifest.json" in e for e in self.prepare()))

    def test_rel_ac8_empty_unreleased(self) -> None:
        self.repo.evidence()
        self.repo.write("app/CHANGELOG.md", CHANGELOG.replace("- Add the second thing.\n- Add the third thing.\n", ""))
        self.repo.commit("empty")
        self.assertTrue(any("Unreleased" in e for e in self.prepare()))

    def test_rel_ac8_missing_or_dirty_evidence(self) -> None:
        self.assertTrue(any("evidence/app-v0.2.0" in e for e in self.prepare()))
        folder = self.repo.evidence()
        (folder / "leak.txt").write_text(f"{FAKE_ATODE}\n", encoding="utf-8")
        self.repo.commit("leak")
        self.assertTrue(self.prepare())

    def test_rel_ac8_writes_github_outputs(self) -> None:
        self.repo.evidence()
        self.repo.commit("evidence")
        output = self.repo.tmp / "gh-output"
        env = dict(self.repo.env, GITHUB_OUTPUT=str(output))
        result = subprocess.run(
            [sys.executable, str(ROOT / "scripts" / "release.py"), "prepare", "--component", "app",
             "--version", "0.2.0", "--ref", "refs/heads/main"],
            cwd=self.repo.path, env=env, capture_output=True, text=True,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        text = output.read_text(encoding="utf-8")
        self.assertIn("tag=app-v0.2.0\n", text)
        self.assertIn("build=\n", text)
        # GH50-AC2: a component with no macOS build gets empty values.
        self.assertIn("macos_build=\n", text)
        self.assertIn("macos_assets=\n", text)

    def test_gh50_ac2_writes_the_macos_build_and_assets(self) -> None:
        toml = self.repo.path / "releases.toml"
        toml.write_text(
            toml.read_text(encoding="utf-8")
            + 'macos_build = "app:build:macos"\nmacos_assets = ["build/app-*-macos-arm64.tar.gz"]\n',
            encoding="utf-8",
        )
        self.repo.evidence()
        self.repo.commit("evidence and macos")
        output = self.repo.tmp / "gh-output"
        env = dict(self.repo.env, GITHUB_OUTPUT=str(output))
        result = subprocess.run(
            [sys.executable, str(ROOT / "scripts" / "release.py"), "prepare", "--component", "app",
             "--version", "0.2.0", "--ref", "refs/heads/main"],
            cwd=self.repo.path, env=env, capture_output=True, text=True,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        text = output.read_text(encoding="utf-8")
        self.assertIn("macos_build=app:build:macos\n", text)
        self.assertIn("macos_assets=build/app-*-macos-arm64.tar.gz\n", text)

    def test_gh50_ac2_cli_and_mcp_name_the_macos_build(self) -> None:
        components = release.load_components(ROOT)
        for name in ("cli", "mcp"):
            with self.subTest(name):
                self.assertEqual(components[name].macos_build, "cli:build:macos")
                self.assertEqual(components[name].macos_assets, ["build/cli/atode-cli-*-macos-arm64.tar.gz"])
        for name in ("server", "alfred"):
            self.assertEqual(components[name].macos_build, "", name)
            self.assertEqual(components[name].macos_assets, [], name)


class CutTest(RepoTest):
    def test_rel_ac10_cut_writes_the_changelog_and_the_notes(self) -> None:
        self.repo.evidence()
        commit = self.repo.commit("evidence")
        assets = self.repo.tmp / "assets"
        assets.mkdir()
        (assets / "app-0.2.0.zip").write_bytes(b"zip")
        notes = release.cut(
            self.repo.path, "app", "0.2.0", "2026-12-08", commit,
            "https://github.com/o/r/actions/runs/1", assets,
        )
        changelog = (self.repo.path / "app" / "CHANGELOG.md").read_text(encoding="utf-8")
        self.assertIn("## [0.2.0] - 2026-12-08", changelog)
        self.assertEqual(release.unreleased_entries(changelog), [])
        text = notes.read_text(encoding="utf-8")
        self.assertLess(text.index("- Add the second thing."), text.index("All checks passed."))
        self.assertIn("smoke-output.txt", text)
        self.assertIn("app-0.2.0.zip", text)
        self.assertNotIn("`NOTES.md`", text)
        self.assertIn(commit[:12], text)
        self.assertIn("https://github.com/o/r/actions/runs/1", text)
        files = release.release_files(self.repo.path, "app-v0.2.0", assets)
        self.assertEqual(sorted(p.name for p in files), ["app-0.2.0.zip", "smoke-output.txt"])

    def test_rel_ac11_asset_names_must_be_unique(self) -> None:
        self.repo.evidence()
        self.repo.commit("evidence")
        assets = self.repo.tmp / "assets"
        assets.mkdir()
        (assets / "smoke-output.txt").write_text("other\n", encoding="utf-8")
        with self.assertRaises(release.ReleaseError):
            release.release_files(self.repo.path, "app-v0.2.0", assets)


class PushTest(RepoTest):
    """REL-AC11: push the changelog commit to main, then the tag."""

    def cut_and_commit(self) -> tuple[str, str]:
        self.repo.evidence()
        verified = self.repo.commit("evidence")
        self.repo.git("push", "--quiet", "origin", "main")
        release.cut(self.repo.path, "app", "0.2.0", "2026-12-08", verified, "run", None)
        changelog_commit = self.repo.commit("chore(release): app 0.2.0")
        return verified, changelog_commit

    def remote_rev(self, ref: str) -> str:
        return self.repo.git_at(self.repo.remote, "rev-parse", ref)

    def other_clone_pushes(self, edit) -> None:
        other = self.repo.tmp / "other"
        self.repo.git_at(self.repo.tmp, "clone", "--quiet", str(self.repo.remote), str(other))
        edit(other)
        self.repo.git_at(other, "add", "-A")
        self.repo.git_at(other, "commit", "--quiet", "--no-gpg-sign", "-m", "other agent")
        self.repo.git_at(other, "push", "--quiet", "origin", "main")

    def test_rel_ac11_fast_forward(self) -> None:
        verified, commit = self.cut_and_commit()
        release.push_release(self.repo.path, "app", "0.2.0", verified, commit, env=self.repo.env)
        self.assertEqual(self.remote_rev("main"), commit)
        self.assertEqual(self.remote_rev("app-v0.2.0^{commit}"), commit)

    def test_rel_ac11_main_moved_keeps_the_other_commit_and_its_entry(self) -> None:
        verified, commit = self.cut_and_commit()

        def edit(other: Path) -> None:
            (other / "lib" / "core.txt").write_text("core two\n", encoding="utf-8")
            path = other / "app" / "CHANGELOG.md"
            path.write_text(
                path.read_text(encoding="utf-8").replace("- Add the third thing.\n", "- Add the third thing.\n- Newer.\n"),
                encoding="utf-8",
            )

        self.other_clone_pushes(edit)
        # An agent's clone from before the release; it fetches after.
        clone = self.repo.tmp / "fresh"
        self.repo.git_at(self.repo.tmp, "clone", "--quiet", str(self.repo.remote), str(clone))
        release.push_release(self.repo.path, "app", "0.2.0", verified, commit, env=self.repo.env)
        main = self.remote_rev("main")
        self.assertNotEqual(main, commit)
        changelog = self.repo.git_at(self.repo.remote, "show", "main:app/CHANGELOG.md")
        self.assertEqual(release.unreleased_entries(changelog), ["- Newer."])
        self.assertIn("## [0.2.0] - 2026-12-08", changelog)
        self.assertEqual(self.repo.git_at(self.repo.remote, "show", "main:lib/core.txt"), "core two")
        # The tag stays on the verified tree plus its changelog commit, and
        # main merges that commit, so a plain fetch gets the tag.
        self.assertEqual(self.remote_rev("app-v0.2.0^{commit}"), commit)
        merged = subprocess.run(
            ["git", "merge-base", "--is-ancestor", commit, main],
            cwd=self.repo.remote, env=self.repo.env, check=False,
        )
        self.assertEqual(merged.returncode, 0)
        self.repo.git_at(clone, "fetch", "--quiet")
        self.repo.git_at(clone, "merge", "--quiet", "--ff-only", "origin/main")
        self.assertIn("app-v0.2.0", self.repo.git_at(clone, "tag", "--list").split())
        self.assertEqual(release.unreleased_errors(clone, env=self.repo.env), [])

    def test_rel_ac11_main_that_keeps_moving_fails_and_publishes_nothing(self) -> None:
        verified, commit = self.cut_and_commit()
        self.other_clone_pushes(lambda other: (other / "lib" / "core.txt").write_text("x\n", encoding="utf-8"))
        before = self.remote_rev("main")
        with self.assertRaises(release.ReleaseError) as caught:
            release.push_release(self.repo.path, "app", "0.2.0", verified, commit, env=self.repo.env, attempts=1)
        self.assertIn("main moved 1 times", str(caught.exception))
        self.assertEqual(self.remote_rev("main"), before)
        tags = self.repo.git_at(self.repo.remote, "tag", "--list")
        self.assertNotIn("app-v0.2.0", tags.split())

    def test_rel_ac11_push_tries_three_times_by_default(self) -> None:
        import inspect
        self.assertEqual(inspect.signature(release.push_release).parameters["attempts"].default, 3)

    def test_rel_ac11_a_rejected_push_for_another_reason_shows_git_error(self) -> None:
        verified, commit = self.cut_and_commit()
        self.repo.git("remote", "set-url", "origin", str(self.repo.tmp / "missing.git"))
        with self.assertRaises(release.ReleaseError) as caught:
            release.push_release(self.repo.path, "app", "0.2.0", verified, commit, env=self.repo.env, attempts=1)
        self.assertNotIn("main moved", str(caught.exception))
        self.assertIn("missing.git", str(caught.exception))

    def test_rel_ac11_a_changed_entry_fails_and_publishes_nothing(self) -> None:
        verified, commit = self.cut_and_commit()

        def edit(other: Path) -> None:
            path = other / "app" / "CHANGELOG.md"
            path.write_text(
                path.read_text(encoding="utf-8").replace("- Add the third thing.", "- Add the 3rd thing."),
                encoding="utf-8",
            )

        self.other_clone_pushes(edit)
        before = self.remote_rev("main")
        with self.assertRaises(release.ReleaseError):
            release.push_release(self.repo.path, "app", "0.2.0", verified, commit, env=self.repo.env)
        self.assertEqual(self.remote_rev("main"), before)
        result = subprocess.run(
            ["git", "rev-parse", "--verify", "--quiet", "refs/tags/app-v0.2.0"],
            cwd=self.repo.remote, env=self.repo.env, capture_output=True, text=True,
        )
        self.assertNotEqual(result.returncode, 0)


class SumsTest(unittest.TestCase):
    """GH50-AC4."""

    def setUp(self) -> None:
        self.dir = Path(self.enterContext(tempfile.TemporaryDirectory()))

    def write(self, name: str, data: bytes) -> None:
        (self.dir / name).write_bytes(data)

    def test_gh50_ac4_lists_every_archive_with_its_sha256(self) -> None:
        import hashlib

        archives = {
            "atode-cli-1.2.3-linux-arm64.tar.gz": b"linux arm64",
            "atode-cli-1.2.3-linux-x64.tar.gz": b"linux x64",
            "atode-cli-1.2.3-macos-arm64.tar.gz": b"macos arm64",
        }
        for name, data in archives.items():
            self.write(name, data)
        self.write("SHA256SUMS", b"stale  atode-cli-1.2.3-linux-x64.tar.gz\n")
        self.write("unlisted.zip", b"not a tar archive, and not in the sums")
        self.write("notes.txt", b"not an archive")
        self.assertTrue(release.write_sums(self.dir))
        lines = (self.dir / "SHA256SUMS").read_text(encoding="utf-8").splitlines()
        self.assertEqual(
            lines,
            [f"{hashlib.sha256(data).hexdigest()}  {name}" for name, data in sorted(archives.items())],
        )

    def test_gh50_ac4_keeps_a_listed_file_of_another_type(self) -> None:
        import hashlib

        # The Alfred release lists a .alfredworkflow file and has no .tar.gz.
        self.write("Atode-0.1.0.alfredworkflow", b"workflow")
        self.write("SHA256SUMS", b"stale *Atode-0.1.0.alfredworkflow\n")
        self.assertTrue(release.write_sums(self.dir))
        self.assertEqual(
            (self.dir / "SHA256SUMS").read_text(encoding="utf-8"),
            f"{hashlib.sha256(b'workflow').hexdigest()}  Atode-0.1.0.alfredworkflow\n",
        )

    def test_gh30_adds_the_macos_dmg_of_the_desktop_app(self) -> None:
        import hashlib

        # The Linux job lists the .deb and the tarball; the macOS job adds
        # the .dmg after it.
        assets = {
            "Atode-0.1.0-macos-arm64.dmg": b"dmg",
            "atode-desktop-0.1.0-linux-x64.tar.gz": b"tarball",
            "atode-desktop_0.1.0_amd64.deb": b"deb",
        }
        for name, data in assets.items():
            self.write(name, data)
        self.write(
            "SHA256SUMS",
            b"stale  atode-desktop_0.1.0_amd64.deb\nstale  atode-desktop-0.1.0-linux-x64.tar.gz\n",
        )
        self.assertTrue(release.write_sums(self.dir))
        lines = (self.dir / "SHA256SUMS").read_text(encoding="utf-8").splitlines()
        self.assertEqual(
            lines,
            [f"{hashlib.sha256(data).hexdigest()}  {name}" for name, data in sorted(assets.items())],
        )

    def test_gh19_ac9_adds_the_ios_simulator_zip_of_the_mobile_app(self) -> None:
        import hashlib

        # The Linux job lists the APK; the macOS job adds the simulator zip.
        assets = {
            "atode-mobile-0.2.0-ios-simulator.zip": b"zip",
            "atode-mobile-0.2.0.apk": b"apk",
        }
        for name, data in assets.items():
            self.write(name, data)
        self.write("SHA256SUMS", b"stale  atode-mobile-0.2.0.apk\n")
        self.assertTrue(release.write_sums(self.dir))
        lines = (self.dir / "SHA256SUMS").read_text(encoding="utf-8").splitlines()
        self.assertEqual(
            lines,
            [f"{hashlib.sha256(data).hexdigest()}  {name}" for name, data in sorted(assets.items())],
        )

    def test_gh50_ac4_fails_when_a_listed_file_is_missing(self) -> None:
        self.write("a.tar.gz", b"a")
        for name in ("gone.tar.gz", "../outside.tar.gz"):
            with self.subTest(name):
                self.write("SHA256SUMS", f"stale  {name}\n".encode())
                with self.assertRaises(release.ReleaseError):
                    release.write_sums(self.dir)

    def test_gh50_ac4_changes_nothing_without_a_sums_file(self) -> None:
        self.write("app.zip", b"zip")
        self.assertFalse(release.write_sums(self.dir))
        self.assertEqual(sorted(p.name for p in self.dir.iterdir()), ["app.zip"])

    def test_gh50_ac4_the_command_runs(self) -> None:
        self.write("a.tar.gz", b"a")
        self.write("SHA256SUMS", b"")
        result = subprocess.run(
            [sys.executable, str(ROOT / "scripts" / "release.py"), "sums", "--assets", str(self.dir)],
            capture_output=True, text=True,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("  a.tar.gz", (self.dir / "SHA256SUMS").read_text(encoding="utf-8"))


class WorkflowFileTest(unittest.TestCase):
    def setUp(self) -> None:
        self.release = (ROOT / ".github" / "workflows" / "release.yml").read_text(encoding="utf-8")

    def test_rel_ac7_trigger_runners_permissions_and_pins(self) -> None:
        self.assertRegex(self.release, r"(?m)^on:\n  workflow_dispatch:\n    inputs:\n")
        self.assertNotRegex(self.release, r"(?m)^  (push|pull_request|schedule|workflow_run):")
        self.assertIn("component:", self.release)
        self.assertIn("version:", self.release)
        self.assertRegex(self.release, r"(?m)^permissions:\n  contents: read\n")
        runs_on = re.findall(r"runs-on: (\S+)", self.release)
        self.assertTrue(runs_on)
        # GH50-AC3, GH21-AC1, GH124-AC2, GH158-AC1: only the xcode, macos,
        # testflight, and notarize jobs leave ubuntu-latest. GH68-AC1: they use the Xcode 27 image.
        self.assertEqual(
            sorted(runs_on),
            ["ubuntu-latest", "ubuntu-latest", "ubuntu-latest", "ubuntu-latest", "ubuntu-latest", "xcode-27", "xcode-27", "xcode-27", "xcode-27"],
        )
        self.assertNotIn("macos-latest", self.release)
        writes = re.findall(r"contents: write", self.release)
        self.assertEqual(len(writes), 1)
        publish = self.release[self.release.index("  publish:"):]
        self.assertIn("contents: write", publish)
        for use in re.findall(r"uses: (\S+)", self.release):
            with self.subTest(use):
                self.assertRegex(use, r"^[\w.-]+/[\w.-]+@[0-9a-f]{40}$")

    def test_rel_ac9_jobs_run_prepare_verify_and_publish_in_order(self) -> None:
        self.assertIn("release.py prepare", self.release)
        verify = self.release[self.release.index("  verify:"):self.release.index("  publish:")]
        self.assertIn("needs: [prepare, xcode]", verify)
        self.assertIn("mise run verify", verify)
        self.assertIn("if-no-files-found: error", verify)
        publish = self.release[self.release.index("  publish:"):]
        self.assertIn("release.py cut", publish)
        self.assertIn("release.py push", publish)
        self.assertIn("gh release create", publish)

    def test_gh86_ac12_the_image_job_pushes_the_server_image(self) -> None:
        job = self.job("image")
        self.assertIn("needs: [prepare, verify]", job)
        # The xcode job is skipped for the server, so the job states its rule.
        self.assertIn(
            "if: ${{ !cancelled() && inputs.component == 'server' && needs.verify.result == 'success' }}",
            job,
        )
        self.assertIn("runs-on: ubuntu-latest", job)
        self.assertIn("packages: write", job)
        self.assertNotIn("contents: write", job)
        self.assertIn("persist-credentials: false", job)
        self.assertIn("run: mise run server:image", job)
        # A fresh checkout has no packages, and the image compiles the web app.
        self.assertLess(job.index("run: mise run dart:get"), job.index("run: mise run server:image"))
        self.assertIn('target="ghcr.io/nakamadevs/atode-server:$VERSION"', job)
        self.assertIn("--password-stdin", job)
        self.assertIn('docker push "$target"', job)
        self.assertIn("ghcr.io/nakamadevs/atode-server@sha256:", job)
        self.assertIn('echo "digest=$digest" >> "$GITHUB_OUTPUT"', job)
        self.assertIn("digest: ${{ steps.push.outputs.digest }}", job)

    def push_image(self, *digests: str) -> tuple[subprocess.CompletedProcess[str], str]:
        """Runs the push step of the image job with a fake docker."""
        step = self.job("image").split("        run: |\n", 1)[1]
        lines = []
        for line in step.splitlines():
            if line and not line.startswith("          "):
                break
            lines.append(line[10:])
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            (root / "build" / "server").mkdir(parents=True)
            (root / "build" / "server" / "image-tag").write_text("atode-server:1.2.3-abc\n")
            (root / "digests").write_text("".join(f"{digest}\n" for digest in digests))
            docker = root / "docker"
            # As Docker: `index` gives one entry, `range` gives all of them.
            docker.write_text(
                "#!/bin/sh\n"
                'case "$*" in\n'
                f'  *"inspect"*"index .RepoDigests 0"*) head -n 1 "{root}/digests" ;;\n'
                f'  *"inspect"*"range .RepoDigests"*) cat "{root}/digests" ;;\n'
                "esac\n"
            )
            docker.chmod(0o755)
            output = root / "output"
            output.touch()
            result = subprocess.run(
                ["bash", "-e", "-c", "\n".join(lines)], cwd=root, capture_output=True, text=True, check=False,
                env={"PATH": f"{root}:/usr/bin:/bin", "VERSION": "1.2.3", "GH_TOKEN": "x", "ACTOR": "a",
                     "GITHUB_OUTPUT": str(output)},
            )
            return result, output.read_text()

    def test_gh86_ac12_the_digest_is_the_one_of_the_registry(self) -> None:
        # Docker with the containerd image store also lists the local name.
        local = "atode-server@sha256:" + "a" * 64
        pushed = "ghcr.io/nakamadevs/atode-server@sha256:" + "b" * 64
        for digests in ((local, pushed), (pushed, local), (pushed,)):
            with self.subTest(digests):
                result, output = self.push_image(*digests)
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                self.assertEqual(output, f"digest={pushed}\n")
        result, output = self.push_image(local)
        self.assertEqual(result.returncode, 1)
        self.assertIn("has no GHCR digest", result.stdout)
        self.assertEqual(output, "")

    def test_gh86_ac12_publish_waits_for_the_image_and_names_its_digest(self) -> None:
        publish = self.job("publish")
        self.assertIn("needs: [prepare, verify, macos, testflight, play, notarize, image]", publish)
        self.assertIn("(needs.image.result == 'success' || needs.image.result == 'skipped')", publish)
        notes = publish[publish.index("Name the server image in the notes"):publish.index("Create the GitHub release")]
        self.assertIn("if: needs.image.outputs.digest != ''", notes)
        self.assertIn("DIGEST: ${{ needs.image.outputs.digest }}", notes)
        self.assertIn("build/release/notes.md", notes)

    def job(self, name: str) -> str:
        """The text of one job of the release workflow."""
        match = re.search(rf"(?ms)^  {name}:\n(.*?)(?=^  [a-z]+:\n|\Z)", self.release)
        self.assertIsNotNone(match, name)
        return match.group(1)

    def test_gh50_ac3_the_macos_job_builds_only_for_a_component_that_asks(self) -> None:
        macos = self.job("macos")
        self.assertIn("runs-on: xcode-27", macos)
        self.assertIn("needs: [prepare, xcode]", macos)
        self.assertIn("if: needs.prepare.outputs.macos_build != ''", macos)
        self.assertNotIn("contents: write", macos)
        self.assertIn('mise run "$BUILD"', macos)
        self.assertIn("BUILD: ${{ needs.prepare.outputs.macos_build }}", macos)
        self.assertIn("path: ${{ needs.prepare.outputs.macos_assets }}", macos)
        self.assertIn("if-no-files-found: error", macos)
        self.assertIn("persist-credentials: false", macos)
        for name in ("prepare", "verify", "publish"):
            self.assertIn("runs-on: ubuntu-latest", self.job(name), name)
        prepare = self.job("prepare")
        self.assertIn("macos_build: ${{ steps.prepare.outputs.macos_build }}", prepare)
        self.assertIn("macos_assets: ${{ steps.prepare.outputs.macos_assets }}", prepare)

    def test_gh124_ac2_the_xcode_job_runs_only_the_check(self) -> None:
        job = self.job("xcode")
        self.assertIn("needs: prepare\n", job)
        self.assertIn("if: needs.prepare.outputs.macos_build != ''", job)
        self.assertIn("persist-credentials: false", job)
        self.assertNotIn("contents: write", job)
        self.assertNotIn("secrets.", job)
        steps = job[job.index("    steps:"):]
        self.assertEqual(steps.count("      - "), 2, steps)

    def test_gh124_ac2_ac5_verify_waits_for_the_xcode_job(self) -> None:
        verify = self.job("verify")
        self.assertIn("needs: [prepare, xcode]", verify)
        # A refused image skips verify. A component with no macOS build skips
        # the xcode job, and verify runs.
        self.assertIn(
            "if: ${{ !cancelled() && needs.prepare.result == 'success' && "
            "(needs.xcode.result == 'success' || needs.xcode.result == 'skipped') }}",
            verify,
        )

    def test_gh68_ac2_the_macos_jobs_select_and_check_the_pinned_xcode(self) -> None:
        for name in ("xcode", "macos", "testflight", "notarize"):
            with self.subTest(name):
                job = self.job(name)
                self.assertIn("runs-on: xcode-27", job)
                self.assertIn(
                    "DEVELOPER_DIR: /Applications/Xcode_27.2.app/Contents/Developer", job
                )
                self.assertIn('ATODE_XCODE_VERSION: "27.2"', job)
                self.assertIn("ATODE_XCODE_BUILD: 27B52", job)
                steps = job[job.index("    steps:"):]
                checkout = steps.index("actions/checkout@")
                check = steps.index("run: /usr/bin/python3 scripts/xcode_check.py")
                # The check is the first step after the checkout.
                between = steps[checkout:check]
                self.assertEqual(between.count("      - "), 1, between)

    def test_gh50_ac3_publish_waits_for_the_macos_job(self) -> None:
        publish = self.job("publish")
        self.assertIn("needs: [prepare, verify, macos, testflight, play, notarize, image]", publish)
        # A skipped job in `needs` skips the job, so publish states its rule.
        self.assertIn(
            "if: ${{ !cancelled() && needs.verify.result == 'success' && "
            "(needs.macos.result == 'success' || needs.macos.result == 'skipped') && "
            "(needs.testflight.result == 'success' || needs.testflight.result == 'skipped') && "
            "(needs.play.result == 'success' || needs.play.result == 'skipped') && "
            "(needs.notarize.result == 'success' || needs.notarize.result == 'skipped') && "
            "(needs.image.result == 'success' || needs.image.result == 'skipped') }}",
            publish,
        )
        self.assertIn("name: release-assets-macos", publish)
        self.assertIn("release.py sums --assets build/release-assets", publish)
        # Only a release with a macOS archive needs the new sums.
        sums_step = publish[publish.index("- name: Write SHA256SUMS"):publish.index("release.py sums")]
        self.assertIn("if: needs.prepare.outputs.macos_build != ''", sums_step)
        self.assertLess(publish.index("release.py sums"), publish.index("release.py cut"))

    def test_gh21_ac1_the_testflight_job_uploads_after_verify_and_macos(self) -> None:
        job = self.job("testflight")
        self.assertIn("runs-on: xcode-27", job)
        self.assertIn("needs: [prepare, verify, macos]", job)
        self.assertNotIn("contents: write", job)
        self.assertIn("persist-credentials: false", job)
        self.assertIn("run: mise run mobile:testflight", job)
        self.assertIn("ATODE_IOS_TEAM: SZP43QR59Q", job)

    def test_gh21_ac2_the_testflight_job_runs_only_for_mobile(self) -> None:
        job = self.job("testflight")
        self.assertIn(
            "if: ${{ !cancelled() && inputs.component == 'mobile' && needs.verify.result == 'success' && "
            "needs.macos.result == 'success' }}",
            job,
        )

    def test_gh21_ac3_the_key_is_a_mode_600_file_that_is_deleted(self) -> None:
        job = self.job("testflight")
        # The three secrets go in through env only, never inline in a script.
        for name in ("APP_STORE_CONNECT_KEY_ID", "APP_STORE_CONNECT_ISSUER_ID", "APP_STORE_CONNECT_KEY_P8"):
            with self.subTest(name):
                uses = re.findall(rf"\$\{{\{{ secrets\.{name} \}}\}}", job)
                self.assertTrue(uses, name)
                for line in job.splitlines():
                    if f"secrets.{name}" in line:
                        self.assertRegex(line, rf"^\s+[A-Z0-9_]+: \$\{{\{{ secrets\.{name} \}}\}}$")
        write = job[job.index("- name: Write the API key"):job.index("- name: Upload to TestFlight")]
        self.assertIn("umask 077", write)
        self.assertIn('mktemp -d "$RUNNER_TEMP/', write)
        self.assertIn('printf \'%s\\n\' "$KEY_P8" >', write)
        self.assertIn("chmod 600", write)
        self.assertNotRegex(write, r"(echo|cat)[^\n]*KEY_P8")
        delete = job[job.index("- name: Delete the API key"):]
        self.assertIn("if: always()", delete)
        self.assertIn('rm -rf "$ASC_KEY_DIR"', delete)
        # Nothing in the workflow prints a secret.
        self.assertNotRegex(self.release, r"(echo|printf|cat)[^\n]*secrets\.")

    def test_gh158_ac1_the_notarize_job_signs_only_the_desktop_release(self) -> None:
        job = self.job("notarize")
        self.assertIn("needs: [prepare, verify, macos]", job)
        self.assertIn(
            "if: ${{ !cancelled() && inputs.component == 'desktop' && needs.verify.result == 'success' && "
            "needs.macos.result == 'success' }}",
            job,
        )
        self.assertNotIn("contents: write", job)
        self.assertIn("persist-credentials: false", job)
        self.assertIn("run: mise run desktop:notarize", job)
        self.check_credentials(job, "macos", "mise run desktop:notarize")

    def test_gh67_ac5_each_mobile_release_uploads_to_the_play_internal_track(self) -> None:
        job = self.job("play")
        self.assertIn("needs: [prepare, verify, macos]", job)
        self.assertIn(
            "if: ${{ !cancelled() && inputs.component == 'mobile' && needs.verify.result == 'success' && "
            "needs.macos.result == 'success' }}",
            job,
        )
        self.assertNotIn("contents: write", job)
        self.assertIn("persist-credentials: false", job)
        self.assertIn("ATODE_ANDROID_BUILD_NUMBER=$(python scripts/testflight.py build-number)", job)
        self.assertIn("ATODE_PLAY_RELEASE_STATUS: ${{ vars.ATODE_PLAY_RELEASE_STATUS }}", job)
        self.check_credentials(job, "android", "mise run mobile:play:internal")

    def test_gh158_ac2_publish_takes_only_the_signed_dmg(self) -> None:
        publish = self.job("publish")
        unsigned = publish[:publish.index("name: release-assets-macos\n")].rsplit("- uses:", 1)[1]
        self.assertIn("if: needs.prepare.outputs.macos_build != '' && inputs.component != 'desktop'", unsigned)
        signed = publish[:publish.index("name: release-assets-macos-signed\n")].rsplit("- uses:", 1)[1]
        self.assertIn("if: inputs.component == 'desktop'", signed)
        self.assertIn("build/desktop/desktop-gatekeeper-output.txt", self.job("notarize"))

    def check_credentials(self, job: str, kind: str, lane: str) -> None:
        """The order that keeps the secrets of a store job safe."""
        order = [f"release-credentials.sh check {kind}", "mise run fastlane:install",
                 f"release-credentials.sh write {kind}", lane, "release-credentials.sh delete"]
        places = [job.index(part) for part in order]
        self.assertEqual(places, sorted(places))
        delete = job[:places[-1]].rsplit("- name:", 1)[1]
        self.assertIn("if: always()", delete)
        for line in job.splitlines():
            if "secrets." in line:
                self.assertRegex(line, r"^\s+[A-Z0-9_]+: \$\{\{ secrets\.[A-Z0-9_]+ \}\}$")
        # Both steps get each secret that the script asks for.
        script = (ROOT / "scripts" / "release-credentials.sh").read_text(encoding="utf-8")
        names = re.search(rf'{kind}\) echo "([^"]+)"', script)
        self.assertIsNotNone(names)
        for name in names.group(1).split():
            self.assertEqual(job.count(f"          {name}: ${{{{ secrets.{name} }}}}\n"), 2, name)
        install = job[job.index("- name: Install fastlane"):places[1]]
        self.assertNotIn("secrets.", install)

    def test_gh21_ac1_only_the_store_jobs_read_secrets(self) -> None:
        for name in ("prepare", "verify", "macos", "publish"):
            with self.subTest(name):
                self.assertNotIn("secrets.", self.job(name))

    def test_gh50_ac5_no_pull_request_or_push_starts_a_macos_job(self) -> None:
        workflows = sorted((ROOT / ".github" / "workflows").glob("*.y*ml"))
        self.assertTrue(workflows)
        with_macos = []
        for path in workflows:
            text = path.read_text(encoding="utf-8")
            # A macOS runner: a macos label, or the Xcode image (GH-68).
            labels = "".join(re.findall(r"runs-on:[^\n]*\n(?:\s+-[^\n]*\n)*", text))
            if re.search(r"macos|xcode-", labels):
                with_macos.append(path.name)
                self.assertNotRegex(text, r"(?m)^  (push|pull_request|pull_request_target|schedule|workflow_run):", path.name)
                self.assertNotRegex(text, r"(?m)^on:\s*\[?[^\n]*(push|pull_request)", path.name)
                self.assertRegex(text, r"(?m)^on:\n  workflow_dispatch:", path.name)
        self.assertEqual(with_macos, ["release.yml"])

    def test_rel_ac12_ci_runs_by_hand_only(self) -> None:
        ci = (ROOT / ".github" / "workflows" / "ci.yml").read_text(encoding="utf-8")
        self.assertRegex(ci, r"(?m)^on:\n  workflow_dispatch:\n\n")
        self.assertNotIn("tags:", ci)


if __name__ == "__main__":
    unittest.main()
