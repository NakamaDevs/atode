"""Tests for the M7 deploy scripts. Run with `mise run scripts:test`.

deploy/install-exe.sh and deploy/backup.sh run on the VM. Here they run in a
temporary root with fake `docker`, `openssl`, `sudo`, `systemctl`, and `curl`
commands that log their arguments. scripts/deploy.sh runs on the Mac; the
test checks only that it refuses a dirty worktree before it builds or ships.
"""

from __future__ import annotations

import os
import shutil
import stat
import subprocess
import tempfile
import time
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DEPLOY = ROOT / "deploy"
SECRET = "f" * 64
IMAGE_ID = "sha256:" + "a" * 64
RELEASE = "0.1.0-0123456789ab"

FAKES = {
    # Logs every call. `image inspect` prints FAKE_LOADED_ID. `compose ps`
    # prints a container ID when FAKE_PG_RUNNING=1. `compose exec` writes a
    # fake dump, or fails when FAKE_DUMP_FAILS=1. `compose up` fails when
    # FAKE_UP_FAILS names the release in the current directory.
    "docker": r"""#!/bin/sh
echo "docker $* [cwd=$(pwd)]" >>"$FAKE_LOG"
case "$1 $2" in
  "image inspect") echo "$FAKE_LOADED_ID" ;;
  "load --input")
    [ "${FAKE_LOAD_FAILS:-0}" = 1 ] && { echo "load failed" >&2; exit 1; }
    cat "$3" >/dev/null ;;
  "compose ps") [ "${FAKE_PG_RUNNING:-0}" = 1 ] && echo c0ffee ;;
  "compose exec")
    case "$*" in
      *pg_restore*|*dropdb*|*createdb*)
        [ "${FAKE_RESTORE_FAILS:-0}" = 1 ] && { echo "restore failed" >&2; exit 1; }
        case "$*" in *pg_restore*) cat >/dev/null ;; esac
        exit 0 ;;
    esac
    [ "${FAKE_DUMP_FAILS:-0}" = 1 ] && { echo "pg_dump: error" >&2; exit 1; }
    echo "PGDMP-fake" ;;
  "compose up")
    case "$(pwd -P)" in *"${FAKE_UP_FAILS:-no-such-release}"*) exit 1 ;; esac ;;
esac
exit 0
""",
    "openssl": """#!/bin/sh
echo "openssl $*" >>"$FAKE_LOG"
echo "$FAKE_SECRET"
""",
    "sudo": """#!/bin/sh
echo "sudo $*" >>"$FAKE_LOG"
exec "$@"
""",
    "systemctl": """#!/bin/sh
echo "systemctl $*" >>"$FAKE_LOG"
[ "${FAKE_SYSTEMCTL_FAILS:-0}" = 1 ] && exit 1
exit 0
""",
    # Logs the arguments, never the header file content.
    "curl": """#!/bin/sh
echo "curl $*" >>"$FAKE_LOG"
echo "${FAKE_CURL_CODE:-200}"
""",
    "ssh": """#!/bin/sh
echo "ssh $*" >>"$FAKE_LOG"
exit 0
""",
}


class Box:
    """A temporary VM root with fakes on PATH and an uploaded release."""

    def __init__(self) -> None:
        self.tmp = Path(tempfile.mkdtemp())
        self.root = self.tmp / "atode"
        self.bin = self.tmp / "bin"
        self.units = self.tmp / "systemd"
        self.log = self.tmp / "calls.log"
        self.bin.mkdir()
        self.units.mkdir()
        self.log.touch()
        for name, body in FAKES.items():
            path = self.bin / name
            path.write_text(body, encoding="utf-8")
            path.chmod(0o755)
        self.env = {
            "PATH": f"{self.bin}:/usr/bin:/bin",
            "HOME": str(self.tmp),
            "ATODE_ROOT": str(self.root),
            "ATODE_SYSTEMD_DIR": str(self.units),
            "ATODE_WAIT_SECONDS": "2",
            "FAKE_LOG": str(self.log),
            "FAKE_SECRET": SECRET,
            "FAKE_LOADED_ID": IMAGE_ID,
        }

    def upload(self, release: str = RELEASE, image_id: str = IMAGE_ID) -> Path:
        incoming = self.root / "incoming" / release
        shutil.rmtree(incoming, ignore_errors=True)
        incoming.mkdir(parents=True)
        for name in ("install-exe.sh", "backup.sh", "compose.yaml", "owner.env"):
            shutil.copy(DEPLOY / name, incoming / name)
        (incoming / "image.tar.gz").write_bytes(b"fake image")
        (incoming / "release.env").write_text(
            f"ATODE_RELEASE={release}\nATODE_IMAGE=atode-server:{release}\nATODE_IMAGE_ID={image_id}\n",
            encoding="utf-8",
        )
        (incoming / ".env").write_text(f"ATODE_IMAGE=atode-server:{release}\n", encoding="utf-8")
        (incoming / "release.json").write_text("{}\n", encoding="utf-8")
        return incoming

    def run(self, script: str, cwd: Path, *args: str, **env: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            ["sh", script, *args], cwd=cwd, env={**self.env, **env},
            capture_output=True, text=True, check=False, timeout=60,
        )

    def install(self, release: str = RELEASE, **env: str) -> subprocess.CompletedProcess[str]:
        return self.run("install-exe.sh", self.root / "incoming" / release, **env)

    def calls(self) -> str:
        return self.log.read_text(encoding="utf-8")

    def close(self) -> None:
        shutil.rmtree(self.tmp, ignore_errors=True)


def mode(path: Path) -> int:
    return stat.S_IMODE(path.stat().st_mode)


class InstallSecretsTest(unittest.TestCase):
    def setUp(self) -> None:
        self.box = Box()
        self.addCleanup(self.box.close)
        self.box.upload()

    def test_M7_AC4_first_install_generates_secrets_with_mode_600(self) -> None:
        result = self.box.install()
        self.assertEqual(result.returncode, 0, result.stderr)
        shared = self.box.root / "shared"
        self.assertEqual(mode(shared), 0o700)
        for name in ("api-token", "db-password", "postgres.env", "server.env"):
            self.assertEqual(mode(shared / name), 0o600, name)
        self.assertEqual((shared / "api-token").read_text().strip(), SECRET)
        self.assertEqual(self.box.calls().count("openssl rand -hex 32"), 2)

    def test_M7_AC4_env_files_split_the_secrets(self) -> None:
        self.box.install()
        shared = self.box.root / "shared"
        postgres = (shared / "postgres.env").read_text()
        server = (shared / "server.env").read_text()
        self.assertEqual(postgres, f"POSTGRES_PASSWORD={SECRET}\n")
        self.assertIn(f"SERVERPOD_DATABASE_PASSWORD={SECRET}\n", server)
        self.assertIn(f"SERVERPOD_PASSWORD_atodeApiToken={SECRET}\n", server)
        self.assertNotIn("atodeApiToken", postgres)

    def test_M7_AC4_never_prints_a_secret(self) -> None:
        result = self.box.install()
        self.assertNotIn(SECRET, result.stdout + result.stderr)
        self.assertNotIn(SECRET, self.box.calls())

    def test_M7_AC4_a_later_install_keeps_the_secrets(self) -> None:
        self.box.install()
        token = self.box.root / "shared" / "api-token"
        token.write_text("kept-token-" + "0" * 40 + "\n")
        self.box.upload(release="0.1.1-0123456789ab")
        result = self.box.install(release="0.1.1-0123456789ab")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(token.read_text(), "kept-token-" + "0" * 40 + "\n")
        self.assertEqual(self.box.calls().count("openssl rand -hex 32"), 2)
        self.assertIn("kept-token-", (self.box.root / "shared" / "server.env").read_text())


class InstallAccessTest(unittest.TestCase):
    def setUp(self) -> None:
        self.box = Box()
        self.addCleanup(self.box.close)
        self.box.upload()
        self.shared = self.box.root / "shared"

    def test_M8_AC19_first_install_writes_access_env_from_owner_env(self) -> None:
        result = self.box.install()
        self.assertEqual(result.returncode, 0, result.stderr)
        access = self.shared / "access.env"
        self.assertEqual(mode(access), 0o600)
        self.assertEqual(access.read_text(), (DEPLOY / "owner.env").read_text())

    def test_M8_AC19_a_later_install_keeps_an_edited_access_env(self) -> None:
        self.box.install()
        access = self.shared / "access.env"
        access.write_text("ATODE_ALLOWED_GITHUB_IDS=1,2\n")
        self.box.upload(release="0.1.1-0123456789ab")
        result = self.box.install(release="0.1.1-0123456789ab")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(access.read_text(), "ATODE_ALLOWED_GITHUB_IDS=1,2\n")
        self.assertEqual(mode(access), 0o600)

    def test_M8_AC19_the_oauth_file_is_optional_and_kept_private(self) -> None:
        result = self.box.install()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertFalse((self.shared / "github-oauth.env").exists())

        oauth = self.shared / "github-oauth.env"
        oauth.write_text(f"SERVERPOD_PASSWORD_githubClientSecret={SECRET}\n")
        oauth.chmod(0o644)
        self.box.upload(release="0.1.1-0123456789ab")
        result = self.box.install(release="0.1.1-0123456789ab")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(mode(oauth), 0o600)
        self.assertNotIn(SECRET, result.stdout + result.stderr)
        self.assertNotIn(SECRET, self.box.calls())

    def test_GH55_AC14_the_email_file_is_optional_and_kept_private(self) -> None:
        result = self.box.install()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertFalse((self.shared / "email.env").exists())

        email = self.shared / "email.env"
        email.write_text(f"SERVERPOD_PASSWORD_cloudflareEmailToken={SECRET}\n")
        email.chmod(0o644)
        self.box.upload(release="0.1.1-0123456789ab")
        result = self.box.install(release="0.1.1-0123456789ab")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(mode(email), 0o600)
        self.assertNotIn(SECRET, result.stdout + result.stderr)
        self.assertNotIn(SECRET, self.box.calls())


class InstallReleaseTest(unittest.TestCase):
    def setUp(self) -> None:
        self.box = Box()
        self.addCleanup(self.box.close)

    def test_M7_AC5_installs_the_release_and_points_current_at_it(self) -> None:
        self.box.upload()
        result = self.box.install()
        self.assertEqual(result.returncode, 0, result.stderr)
        target = self.box.root / "releases" / RELEASE
        self.assertTrue((target / "compose.yaml").is_file())
        self.assertEqual(os.readlink(self.box.root / "current"), str(target))
        calls = self.box.calls()
        self.assertIn("docker load --input", calls)
        self.assertIn("docker compose up --detach", calls)
        self.assertIn("http://127.0.0.1:8080/link", calls)
        self.assertIn(f"Installed {RELEASE}", result.stdout)

    def test_M7_AC5_refuses_an_image_with_another_id(self) -> None:
        self.box.upload()
        result = self.box.install(FAKE_LOADED_ID="sha256:" + "b" * 64)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("image ID", result.stderr)
        self.assertFalse((self.box.root / "current").exists())
        self.assertNotIn("compose up", self.box.calls())

    def test_M7_AC5_refuses_to_reinstall_the_current_release(self) -> None:
        self.box.upload()
        self.box.install()
        self.assertFalse((self.box.root / "incoming" / RELEASE).exists())
        self.box.upload()
        result = self.box.install()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("is the current release", result.stderr)
        self.assertTrue((self.box.root / "releases" / RELEASE / "compose.yaml").exists())

    def test_M7_AC5_backs_up_a_running_database_first(self) -> None:
        self.box.upload()
        self.assertEqual(self.box.install().returncode, 0)
        new_release = "0.1.1-0123456789ab"
        self.box.upload(release=new_release)
        self.box.log.write_text("")
        result = self.box.install(release=new_release, FAKE_PG_RUNNING="1")
        self.assertEqual(result.returncode, 0, result.stderr)
        backup = self.box.root / "shared" / "backups" / f"before-{new_release}.dump"
        self.assertEqual(backup.read_text(), "PGDMP-fake\n")
        calls = self.box.calls()
        self.assertLess(calls.index("compose exec"), calls.index("compose up"))

    def test_M7_AC5_skips_the_backup_on_a_first_install(self) -> None:
        self.box.upload()
        self.box.install()
        self.assertNotIn("compose exec", self.box.calls())

    def install_two(self, **env: str) -> tuple[Path, str, subprocess.CompletedProcess[str]]:
        """Installs RELEASE, then a second release with [env]; returns the
        first release directory, the second name, and its result."""
        self.box.upload()
        self.assertEqual(self.box.install().returncode, 0)
        new_release = "0.1.1-0123456789ab"
        self.box.upload(release=new_release)
        self.box.log.write_text("")
        result = self.box.install(release=new_release, **env)
        return self.box.root / "releases" / RELEASE, new_release, result

    def test_M7_AC5_rolls_back_when_the_new_release_fails(self) -> None:
        old, new_release, result = self.install_two(FAKE_UP_FAILS="0.1.1-")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(os.readlink(self.box.root / "current"), str(old))
        self.assertIn("rolled back", result.stderr)
        self.assertEqual(self.box.calls().count("compose up"), 2)
        self.assertIn(f"[cwd={old}]", self.box.calls())
        self.assertFalse((self.box.root / "releases" / new_release).exists())

    def test_M8_rolls_the_database_back_with_the_release(self) -> None:
        # The new release can have migrated the database before it failed.
        # The old release cannot run on that schema (M8 makes link columns
        # NOT NULL), so the install restores the dump it took first.
        old, new_release, result = self.install_two(FAKE_PG_RUNNING="1", FAKE_UP_FAILS="0.1.1-")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(os.readlink(self.box.root / "current"), str(old))
        calls = self.box.calls()
        new_up = calls.index("compose up")
        old_up = calls.index("compose up", new_up + 1)
        steps = [calls.index(step, new_up) for step in (
            "compose stop server", "dropdb --username atode --force atode",
            "createdb --username atode atode", "pg_restore --username atode --dbname atode",
        )]
        self.assertEqual(steps, sorted(steps))
        self.assertLess(steps[-1], old_up)
        self.assertIn(f"before-{new_release}.dump", result.stderr)
        self.assertIn("rolled back", result.stderr)

    def test_M8_a_failed_restore_does_not_start_the_old_release(self) -> None:
        old, new_release, result = self.install_two(
            FAKE_PG_RUNNING="1", FAKE_UP_FAILS="0.1.1-", FAKE_RESTORE_FAILS="1",
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("restore", result.stderr)
        self.assertIn(f"before-{new_release}.dump", result.stderr)
        self.assertEqual(self.box.calls().count("compose up"), 1)
        self.assertNotIn(f"compose up --detach --remove-orphans [cwd={old}]", self.box.calls())

    def test_M7_AC5_says_when_the_rollback_fails_too(self) -> None:
        _, _, result = self.install_two(FAKE_UP_FAILS="releases/0.1.")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("failed too", result.stderr)

    def test_M7_AC5_a_failed_backup_stops_the_install(self) -> None:
        old, new_release, result = self.install_two(FAKE_PG_RUNNING="1", FAKE_DUMP_FAILS="1")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(os.readlink(self.box.root / "current"), str(old))
        self.assertNotIn("compose up", self.box.calls())
        self.assertFalse((self.box.root / "releases" / new_release).exists())

    def test_M7_AC5_a_failed_timer_install_keeps_the_old_release(self) -> None:
        old, new_release, result = self.install_two(FAKE_SYSTEMCTL_FAILS="1")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(os.readlink(self.box.root / "current"), str(old))
        self.assertNotIn("compose up", self.box.calls())
        self.assertFalse((self.box.root / "releases" / new_release).exists())

    def test_M7_AC5_a_failed_install_can_be_retried(self) -> None:
        self.box.upload()
        result = self.box.install(FAKE_LOAD_FAILS="1")
        self.assertNotEqual(result.returncode, 0)
        self.assertFalse((self.box.root / "releases" / RELEASE).exists())
        self.box.upload()
        result = self.box.install()
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_M7_AC5_replaces_a_stale_release_that_is_not_current(self) -> None:
        stale = self.box.root / "releases" / RELEASE
        stale.mkdir(parents=True)
        (stale / "left-over").write_text("x")
        self.box.upload()
        result = self.box.install()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertFalse((stale / "left-over").exists())

    def test_M7_AC5_a_first_release_that_fails_leaves_nothing_current(self) -> None:
        self.box.upload()
        result = self.box.install(FAKE_UP_FAILS=RELEASE)
        self.assertNotEqual(result.returncode, 0)
        self.assertFalse(os.path.lexists(self.box.root / "current"))
        self.assertFalse((self.box.root / "releases" / RELEASE).exists())

    def test_M7_AC5_each_probe_has_a_time_limit(self) -> None:
        self.box.upload()
        self.box.install()
        self.assertIn("--max-time 5", self.box.calls())

    def test_M7_AC5_drops_the_image_archive_after_a_good_install(self) -> None:
        self.box.upload()
        self.assertEqual(self.box.install().returncode, 0)
        self.assertFalse((self.box.root / "releases" / RELEASE / "image.tar.gz").exists())

    def test_M7_AC5_fails_when_the_api_never_answers(self) -> None:
        self.box.upload()
        result = self.box.install(FAKE_CURL_CODE="000")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("did not answer", result.stderr)

    def test_M7_AC6_installs_the_nightly_backup_timer(self) -> None:
        self.box.upload()
        self.box.install()
        timer = (self.box.units / "atode-backup.timer").read_text()
        service = (self.box.units / "atode-backup.service").read_text()
        self.assertIn("OnCalendar=", timer)
        self.assertIn("Persistent=true", timer)
        self.assertIn("User=exedev", service)
        self.assertIn(f"{self.box.root}/current/backup.sh nightly", service)
        self.assertIn("systemctl enable --now atode-backup.timer", self.box.calls())


class BackupTest(unittest.TestCase):
    def setUp(self) -> None:
        self.box = Box()
        self.addCleanup(self.box.close)
        self.box.upload()
        self.assertEqual(self.box.install().returncode, 0)
        self.backups = self.box.root / "shared" / "backups"

    def backup(self, *args: str, **env: str) -> subprocess.CompletedProcess[str]:
        return self.box.run("backup.sh", self.box.root / "current", *args, **env)

    def test_M7_AC6_nightly_writes_a_mode_600_dump(self) -> None:
        result = self.backup("nightly")
        self.assertEqual(result.returncode, 0, result.stderr)
        dumps = list(self.backups.glob("nightly-*.dump"))
        self.assertEqual(len(dumps), 1)
        self.assertRegex(dumps[0].name, r"^nightly-\d{4}-\d{2}-\d{2}\.dump$")
        self.assertEqual(mode(dumps[0]), 0o600)
        self.assertIn("pg_dump --username atode --dbname atode --format custom", self.box.calls())

    def test_M7_AC6_keeps_the_seven_newest_nightly_dumps(self) -> None:
        self.backups.mkdir(parents=True, exist_ok=True)
        for day in range(1, 10):
            path = self.backups / f"nightly-2026-11-0{day}.dump"
            path.write_text("old")
            # All are younger than 7 days, so only the count decides.
            then = time.time() - (10 - day) * 3600
            os.utime(path, (then, then))
        (self.backups / "before-0.0.1-000000000000.dump").write_text("keep")
        self.assertEqual(self.backup("nightly").returncode, 0)
        nightly = sorted(p.name for p in self.backups.glob("nightly-*.dump"))
        self.assertEqual(len(nightly), 7)
        self.assertNotIn("nightly-2026-11-01.dump", nightly)
        self.assertNotIn("nightly-2026-11-02.dump", nightly)
        self.assertNotIn("nightly-2026-11-03.dump", nightly)
        self.assertTrue((self.backups / "before-0.0.1-000000000000.dump").exists())

    def aged(self, name: str, days: float) -> Path:
        """A file in the backups folder that is this many days old."""
        path = self.backups / name
        path.write_text("old")
        then = time.time() - days * 86400
        os.utime(path, (then, then))
        return path

    def test_GH105_AC13_nightly_deletes_release_dumps_after_28_days(self) -> None:
        old = [
            self.aged("before-0.1.0-0123456789ab.dump", 28.1),
            self.aged("before-0.0.0-restore-20261101t000000.dump", 90),
        ]
        young = self.aged("before-0.2.0-0123456789ab.dump", 27.9)
        self.assertEqual(self.backup("nightly").returncode, 0)
        self.assertEqual([p.name for p in old if p.exists()], [])
        self.assertTrue(young.exists())

    def test_GH105_AC13_nightly_dumps_go_by_age_too(self) -> None:
        # Nights with no dump must not keep an old one longer.
        old = self.aged("nightly-2026-11-01.dump", 7.1)
        young = self.aged("nightly-2026-11-03.dump", 6.9)
        self.assertEqual(self.backup("nightly").returncode, 0)
        self.assertFalse(old.exists())
        self.assertTrue(young.exists())

    def test_GH105_AC13_a_dump_that_was_cut_off_goes_after_a_day(self) -> None:
        old = self.aged("before-0.1.0-0123456789ab.dump.partial", 2.1)
        young = self.aged("before-0.2.0-0123456789ab.dump.partial", 0.1)
        self.assertEqual(self.backup("nightly").returncode, 0)
        self.assertFalse(old.exists())
        self.assertTrue(young.exists())

    def test_GH105_AC14_a_failed_dump_deletes_no_old_dump(self) -> None:
        kept = [
            self.aged("before-0.1.0-0123456789ab.dump", 90),
            self.aged("nightly-2026-11-01.dump", 90),
        ]
        self.assertNotEqual(self.backup("nightly", FAKE_DUMP_FAILS="1").returncode, 0)
        self.assertEqual([p.name for p in kept if not p.exists()], [])

    def test_GH105_AC14_a_release_dump_deletes_nothing(self) -> None:
        old = self.aged("before-0.1.0-0123456789ab.dump", 90)
        self.assertEqual(self.backup("before-0.3.0-0123456789ab").returncode, 0)
        self.assertTrue(old.exists())

    def test_GH105_AC14_the_prune_touches_only_dumps_of_its_own_folder(self) -> None:
        other = self.aged("owner-copy.dump", 90)
        folder = self.backups / "keep"
        folder.mkdir()
        inside = self.aged("keep/before-0.1.0-0123456789ab.dump", 90)
        self.assertEqual(self.backup("nightly").returncode, 0)
        self.assertTrue(other.exists())
        self.assertTrue(inside.exists())

    def test_M7_AC6_a_failed_dump_fails_and_leaves_no_file(self) -> None:
        result = self.backup("nightly", FAKE_DUMP_FAILS="1")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(list(self.backups.glob("nightly-*")), [])

    def test_M7_AC6_refuses_an_unknown_name(self) -> None:
        result = self.backup("../../etc/passwd")
        self.assertNotEqual(result.returncode, 0)


class ImageDigestTest(unittest.TestCase):
    """The VM's Docker uses the containerd image store, whose image ID is the
    OCI manifest digest, so deploy.sh compares that digest, read from the
    archive that `docker save` wrote."""

    def archive(self, index: str) -> Path:
        tmp = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, tmp, True)
        (tmp / "in").mkdir()
        (tmp / "in" / "index.json").write_text(index, encoding="utf-8")
        (tmp / "in" / "manifest.json").write_text("[]", encoding="utf-8")
        out = tmp / "image.tar.gz"
        subprocess.run(["tar", "-czf", str(out), "-C", str(tmp / "in"), "index.json", "manifest.json"], check=True)
        return out

    def digest(self, archive: Path) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            ["sh", str(ROOT / "scripts" / "image-digest.sh"), str(archive)],
            capture_output=True, text=True, check=False, timeout=30,
        )

    def test_M7_AC5_prints_the_manifest_digest_of_a_saved_image(self) -> None:
        digest = "sha256:" + "e" * 64
        index = (
            '{"schemaVersion":2,"mediaType":"application/vnd.oci.image.index.v1+json","manifests":'
            f'[{{"mediaType":"application/vnd.oci.image.manifest.v1+json","digest":"{digest}","size":1764}}]}}'
        )
        result = self.digest(self.archive(index))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout, digest + "\n")

    def test_M7_AC5_refuses_an_archive_with_two_manifests(self) -> None:
        one, two = "sha256:" + "1" * 64, "sha256:" + "2" * 64
        index = f'{{"manifests":[{{"digest":"{one}"}},{{"digest":"{two}"}}]}}'
        result = self.digest(self.archive(index))
        self.assertNotEqual(result.returncode, 0)


class DeployTest(unittest.TestCase):
    def test_M7_AC7_refuses_a_dirty_worktree(self) -> None:
        box = Box()
        self.addCleanup(box.close)
        repo = box.tmp / "repo"
        (repo / "scripts").mkdir(parents=True)
        for name in ("deploy.sh", "atode-hosts.sh"):
            shutil.copy(ROOT / "scripts" / name, repo / "scripts" / name)
        # A clean git: no GIT_* variables from a calling hook, no user config.
        git_env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
        git_env.update(HOME=str(box.tmp), GIT_CONFIG_NOSYSTEM="1")
        git = ["git", "-c", "user.name=t", "-c", "user.email=t@example.com",
               "-c", "commit.gpgsign=false", "-c", "core.hooksPath=/dev/null"]
        subprocess.run([*git, "init", "-q", str(repo)], check=True, env=git_env)
        subprocess.run([*git, "-C", str(repo), "add", "."], check=True, env=git_env)
        subprocess.run([*git, "-C", str(repo), "commit", "-q", "-m", "init"], check=True, env=git_env)
        (repo / "dirty.txt").write_text("x")
        result = subprocess.run(
            ["sh", "scripts/deploy.sh"], cwd=repo, env={**box.env, "PATH": f"{box.bin}:{os.environ['PATH']}"},
            capture_output=True, text=True, check=False, timeout=60,
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("uncommitted changes", result.stderr)
        self.assertNotIn("ssh", box.calls())
        self.assertNotIn("docker", box.calls())


if __name__ == "__main__":
    unittest.main()
