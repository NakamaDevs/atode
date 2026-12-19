"""Tests for the GitHub deployment records of deploy and rollback (issue #15,
REL-AC13 to REL-AC16). Run with `mise run scripts:test`.

scripts/deploy.sh and scripts/rollback.sh run in a temporary Git repository
with fake `gh`, `ssh`, `docker`, and build scripts that log their arguments.
deploy/rollback-exe.sh runs in a temporary VM root with fake `docker` and
`curl`. Git runs with no GIT_* variable, a temporary HOME, and no system
config.
"""

from __future__ import annotations

import json
import os
import shutil
import signal
import subprocess
import tempfile
import unittest
from collections.abc import Iterator
from contextlib import contextmanager
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
COMMIT_RE = r"[0-9a-f]{40}"
TOKEN = "f" * 64
IMAGE_ID = "sha256:" + "a" * 64

FAKES = {
    # Logs each call and its stdin. `api .../commits/<sha>` fails when
    # FAKE_GH_NO_COMMIT=1. A POST to deployments prints the id 4242. The
    # list of production deployments prints FAKE_DEPLOYMENTS (default
    # 4242), and the latest status of deployment <id> is the <id>=<state>
    # entry of FAKE_LATEST. FAKE_GH_INACTIVE_FAILS=1 fails each inactive
    # status.
    "gh": r"""#!/bin/sh
input=
case " $* " in *" --input - "*) input=$(cat) ;; esac
printf 'gh %s\n' "$*" >>"$FAKE_LOG"
[ -n "$input" ] && printf 'stdin %s\n' "$input" >>"$FAKE_LOG"
case "$*" in
  *"/commits/"*) [ "${FAKE_GH_NO_COMMIT:-0}" = 1 ] && { echo "HTTP 422: No commit found" >&2; exit 1; } ;;
  *"/statuses?"*)
    id=$(printf '%s\n' "$*" | sed -n 's#.*/deployments/\([0-9]*\)/statuses.*#\1#p')
    for entry in ${FAKE_LATEST:-}; do
      [ "${entry%%=*}" = "$id" ] && echo "${entry#*=}"
    done ;;
  *"/statuses"*)
    [ "${FAKE_GH_STATUS_FAILS:-0}" = 1 ] && exit 1
    case "$input" in *'"inactive"'*) [ "${FAKE_GH_INACTIVE_FAILS:-0}" = 1 ] && exit 1 ;; esac ;;
  *"/deployments?"*) for id in ${FAKE_DEPLOYMENTS:-4242}; do echo "$id"; done ;;
  *"/deployments"*) echo 4242 ;;
esac
exit 0
""",
    # Logs each call. The install fails when FAKE_INSTALL_FAILS=1. A
    # rollback query prints FAKE_CURRENT and then FAKE_RELEASE_JSON.
    "ssh": r"""#!/bin/sh
printf 'ssh %s\n' "$*" >>"$FAKE_LOG"
case "$*" in
  *install-exe.sh*)
    [ "${FAKE_INSTALL_FAILS:-0}" = 1 ] && exit 1
    [ "${FAKE_INSTALL_INTERRUPTS:-0}" = 1 ] && { kill -INT "$PPID"; sleep 1; exit 130; } ;;
  *"readlink"*)
    printf '%s\n' "${FAKE_CURRENT:-}"
    [ -n "${FAKE_RELEASE_JSON:-}" ] || exit 3
    printf '%s\n' "$FAKE_RELEASE_JSON" ;;
  *"sh -s"*)
    cat >/dev/null
    [ "${FAKE_ROLLBACK_FAILS:-0}" = 1 ] && exit 1
    [ "${FAKE_ROLLBACK_INTERRUPTS:-0}" = 1 ] && { kill -INT "$PPID"; sleep 1; exit 130; } ;;
  *) cat >/dev/null 2>&1 || true ;;
esac
exit 0
""",
    "docker": """#!/bin/sh
printf 'docker %s\\n' "$*" >>"$FAKE_LOG"
case "$1" in save) : >"$3" ;; esac
exit 0
""",
}

SERVER_IMAGE = """#!/bin/sh
echo "server-image" >>"$FAKE_LOG"
mkdir -p build/server
echo 0.2.0-0123456789ab >build/server/release
echo atode-server:0.2.0-0123456789ab >build/server/image-tag
[ "${FAKE_BUILD_FAILS:-0}" = 1 ] && exit 1
exit 0
"""

IMAGE_DIGEST = f"""#!/bin/sh
echo {IMAGE_ID}
"""


@contextmanager
def ignored_sigint() -> Iterator[None]:
    """Ignore SIGINT in this process, as a job started with & in a script does."""
    previous = signal.signal(signal.SIGINT, signal.SIG_IGN)
    try:
        yield
    finally:
        signal.signal(signal.SIGINT, previous)


def default_sigint() -> None:
    """Give the child the default SIGINT action (GH91-AC6).

    A real deploy runs from a terminal. A test that starts as a job with &
    inherits an ignored SIGINT, which the INT trap of the script cannot
    catch, so the child resets it before the script starts.
    """
    signal.signal(signal.SIGINT, signal.SIG_DFL)


class Sandbox:
    def __init__(self) -> None:
        self.tmp = Path(tempfile.mkdtemp())
        self.bin = self.tmp / "bin"
        self.repo = self.tmp / "repo"
        self.log = self.tmp / "calls.log"
        self.bin.mkdir()
        self.log.touch()
        for name, body in FAKES.items():
            (self.bin / name).write_text(body, encoding="utf-8")
            (self.bin / name).chmod(0o755)
        self.git_env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
        self.git_env.update(HOME=str(self.tmp), GIT_CONFIG_NOSYSTEM="1")
        (self.repo / "scripts").mkdir(parents=True)
        (self.repo / "deploy").mkdir()
        for name in ("deploy.sh", "rollback.sh", "github-deployment.sh", "atode-hosts.sh", "dart-packages-check.sh"):
            shutil.copy(ROOT / "scripts" / name, self.repo / "scripts" / name)
        for name in ("compose.yaml", "compose.replication.yaml", "install-exe.sh", "backup.sh", "owner.env", "rollback-exe.sh"):
            shutil.copy(ROOT / "deploy" / name, self.repo / "deploy" / name)
        (self.repo / "scripts" / "server-image.sh").write_text(SERVER_IMAGE, encoding="utf-8")
        (self.repo / "scripts" / "image-digest.sh").write_text(IMAGE_DIGEST, encoding="utf-8")
        for script in (self.repo / "scripts").iterdir():
            script.chmod(0o755)
        (self.repo / ".gitignore").write_text("build/\n.dart_tool/\n", encoding="utf-8")
        (self.repo / ".dart_tool").mkdir()
        (self.repo / ".dart_tool" / "package_config.json").write_text("{}\n", encoding="utf-8")
        self.git("init", "-q")
        self.git("add", ".")
        self.git("commit", "-q", "-m", "init")
        self.commit = self.git("rev-parse", "HEAD")

    def close(self) -> None:
        shutil.rmtree(self.tmp, ignore_errors=True)

    def git(self, *args: str) -> str:
        return subprocess.run(
            ["git", "-c", "user.name=t", "-c", "user.email=t@example.com", "-c", "commit.gpgsign=false",
             "-c", "core.hooksPath=/dev/null", *args],
            cwd=self.repo, env=self.git_env, check=True, capture_output=True, text=True,
        ).stdout.strip()

    def run(self, script: str, *args: str, **extra: str) -> subprocess.CompletedProcess[str]:
        env = dict(self.git_env, PATH=f"{self.bin}:{os.environ['PATH']}", FAKE_LOG=str(self.log), **extra)
        return subprocess.run(
            ["sh", f"scripts/{script}", *args], cwd=self.repo, env=env,
            stdin=subprocess.DEVNULL, capture_output=True, text=True, check=False, timeout=60,
            preexec_fn=default_sigint,
        )

    def calls(self) -> list[str]:
        return self.log.read_text(encoding="utf-8").splitlines()

    def gh_inputs(self) -> list[dict]:
        return [json.loads(line[len("stdin "):]) for line in self.calls() if line.startswith("stdin ")]

    def statuses(self) -> list[str]:
        return [body["state"] for body in self.gh_inputs() if "state" in body]

    def inactive_ids(self) -> list[str]:
        """The deployments that got an inactive status, in call order."""
        calls = self.calls()
        ids = []
        for index, call in enumerate(calls):
            if call.startswith("gh ") and "--method POST" in call and "/statuses" in call:
                body = calls[index + 1] if index + 1 < len(calls) else ""
                if '"inactive"' in body:
                    ids.append(call.split("/deployments/")[1].split("/")[0])
        return ids


# Earlier production deployments, newest first: two are still active.
EARLIER = {"FAKE_DEPLOYMENTS": "4242 4100 4000 3900 3800",
           "FAKE_LATEST": "4242=success 4100=success 4000=inactive 3900=success 3800=failure"}


class DeployRecordTest(unittest.TestCase):
    def setUp(self) -> None:
        self.box = Sandbox()
        self.addCleanup(self.box.close)

    def test_rel_ac13_unpushed_commit_stops_before_any_build_or_upload(self) -> None:
        result = self.box.run("deploy.sh", FAKE_GH_NO_COMMIT="1")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("push the commit first", result.stderr)
        calls = self.box.calls()
        self.assertFalse([c for c in calls if c.startswith(("ssh", "server-image", "docker"))], calls)
        self.assertFalse([c for c in calls if "deployments" in c], calls)

    def test_no_resolved_packages_stops_before_any_build_or_record(self) -> None:
        (self.box.repo / ".dart_tool" / "package_config.json").unlink()
        result = self.box.run("deploy.sh")
        self.assertEqual(result.returncode, 1)
        self.assertIn("mise run dart:get", result.stderr)
        self.assertEqual(self.box.calls(), [])

    def test_rel_ac13_creates_a_production_deployment_then_in_progress(self) -> None:
        result = self.box.run("deploy.sh")
        self.assertEqual(result.returncode, 0, result.stderr)
        calls = self.box.calls()
        create = next(c for c in calls if c.startswith("gh ") and c.rstrip().endswith("/deployments --input - --jq .id"))
        self.assertIn("--method POST", create)
        body = self.box.gh_inputs()[0]
        self.assertEqual(body["ref"], self.box.commit)
        self.assertEqual(body["environment"], "production")
        self.assertEqual(body["task"], "deploy")
        self.assertIs(body["auto_merge"], False)
        self.assertEqual(body["required_contexts"], [])
        self.assertIs(body["production_environment"], True)
        self.assertIn("0.2.0-0123456789ab", body["description"])
        self.assertEqual(body["payload"], {
            "release": "0.2.0-0123456789ab",
            "image": "atode-server:0.2.0-0123456789ab",
            "imageId": IMAGE_ID,
        })
        # in_progress comes before the upload; success after the install.
        first_status = next(i for i, c in enumerate(calls) if "/deployments/4242/statuses" in c)
        first_ssh = next(i for i, c in enumerate(calls) if c.startswith("ssh"))
        self.assertLess(first_status, first_ssh)
        self.assertEqual(self.box.statuses(), ["in_progress", "success"])

    def test_rel_ac14_success_links_the_environment_url(self) -> None:
        self.assertEqual(self.box.run("deploy.sh").returncode, 0)
        final = [b for b in self.box.gh_inputs() if b.get("state") == "success"][0]
        self.assertEqual(final["environment_url"], "https://atode.nakamadevs.com")
        self.assertEqual(final["environment"], "production")

    def test_rel_ac14_failed_install_sets_failure(self) -> None:
        result = self.box.run("deploy.sh", FAKE_INSTALL_FAILS="1")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(self.box.statuses(), ["in_progress", "failure"])

    def test_rel_ac14_a_failed_status_call_does_not_hide_the_deploy_result(self) -> None:
        result = self.box.run("deploy.sh", FAKE_GH_STATUS_FAILS="1")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("deployment", result.stderr)

    def test_rel_ac14_an_interrupt_sets_error_not_failure(self) -> None:
        # The fake ssh sends SIGINT to deploy.sh during the install.
        result = self.box.run("deploy.sh", FAKE_INSTALL_INTERRUPTS="1")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(self.box.statuses(), ["in_progress", "error"])
        final = [b for b in self.box.gh_inputs() if b.get("state") == "error"][0]
        self.assertIn("unknown", final["description"])

    def test_gh91_ac6_a_deploy_interrupt_sets_error_when_the_parent_ignores_sigint(self) -> None:
        # GH-91: a job started with & in a script, such as a parallel test
        # run, starts with SIGINT ignored. The deploy must still see it.
        with ignored_sigint():
            result = self.box.run("deploy.sh", FAKE_INSTALL_INTERRUPTS="1")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(self.box.statuses(), ["in_progress", "error"])

    def test_gh42_success_marks_the_earlier_active_deployments_inactive(self) -> None:
        result = self.box.run("deploy.sh", **EARLIER)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.box.statuses(), ["in_progress", "success", "inactive", "inactive"])
        self.assertEqual(self.box.inactive_ids(), ["4100", "3900"])
        inactive = [b for b in self.box.gh_inputs() if b.get("state") == "inactive"]
        for body in inactive:
            self.assertEqual(body["environment"], "production")
            self.assertIn("4242", body["description"])
        # No record is deleted.
        self.assertFalse([c for c in self.box.calls() if "DELETE" in c])

    def test_gh42_a_failed_deploy_leaves_the_earlier_deployments_active(self) -> None:
        result = self.box.run("deploy.sh", FAKE_INSTALL_FAILS="1", **EARLIER)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(self.box.inactive_ids(), [])
        self.assertFalse([c for c in self.box.calls() if "/deployments?" in c])

    def test_gh42_a_failed_inactive_call_warns_and_keeps_the_deploy_result(self) -> None:
        result = self.box.run("deploy.sh", FAKE_GH_INACTIVE_FAILS="1", **EARLIER)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("could not mark deployment 4100 inactive", result.stderr)
        self.assertIn("could not mark deployment 3900 inactive", result.stderr)

    def test_rel_ac16_no_token_in_any_gh_call(self) -> None:
        self.assertEqual(self.box.run("deploy.sh").returncode, 0)
        log = self.box.log.read_text(encoding="utf-8")
        self.assertNotIn(TOKEN, log)
        self.assertNotIn("api-token", log)
        self.assertNotIn("Authorization", log)
        for name in ("deploy.sh", "rollback.sh", "github-deployment.sh", "atode-hosts.sh"):
            text = (ROOT / "scripts" / name).read_text(encoding="utf-8")
            self.assertNotIn("GH_TOKEN", text, name)
            self.assertNotIn("GITHUB_TOKEN", text, name)


class RollbackRecordTest(unittest.TestCase):
    def setUp(self) -> None:
        self.box = Sandbox()
        self.addCleanup(self.box.close)
        self.release = "0.1.0-6847c117f475"
        self.json = json.dumps({
            "release": self.release, "commit": "6847c117f475" + "0" * 28,
            "image": f"atode-server:{self.release}", "imageId": IMAGE_ID,
        })

    def rollback(self, *args: str, **extra: str) -> subprocess.CompletedProcess[str]:
        env = dict(FAKE_CURRENT="/home/exedev/atode/releases/0.2.0-0123456789ab", FAKE_RELEASE_JSON=self.json)
        env.update(extra)
        return self.box.run("rollback.sh", *args, **env)

    def test_rel_ac15_records_a_rollback_deployment_for_the_release_commit(self) -> None:
        result = self.rollback(self.release)
        self.assertEqual(result.returncode, 0, result.stderr)
        body = self.box.gh_inputs()[0]
        self.assertEqual(body["task"], "deploy:rollback")
        self.assertEqual(body["ref"], "6847c117f475" + "0" * 28)
        self.assertEqual(body["environment"], "production")
        self.assertEqual(body["payload"]["release"], self.release)
        self.assertEqual(self.box.statuses(), ["in_progress", "success"])
        self.assertTrue([c for c in self.box.calls() if c.startswith("ssh") and "sh -s -- " + self.release in c])

    def test_gh42_a_rollback_marks_the_earlier_active_deployments_inactive(self) -> None:
        result = self.rollback(self.release, **EARLIER)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.box.inactive_ids(), ["4100", "3900"])

    def test_rel_ac15_an_interrupt_sets_error(self) -> None:
        result = self.rollback(self.release, FAKE_ROLLBACK_INTERRUPTS="1")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(self.box.statuses(), ["in_progress", "error"])

    def test_gh91_ac6_a_rollback_interrupt_sets_error_when_the_parent_ignores_sigint(self) -> None:
        with ignored_sigint():
            result = self.rollback(self.release, FAKE_ROLLBACK_INTERRUPTS="1")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(self.box.statuses(), ["in_progress", "error"])

    def test_rel_ac15_failed_rollback_sets_failure(self) -> None:
        result = self.rollback(self.release, FAKE_ROLLBACK_FAILS="1")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(self.box.statuses(), ["in_progress", "failure"])

    def test_rel_ac15_refuses_a_release_not_on_the_vm(self) -> None:
        result = self.rollback(self.release, FAKE_RELEASE_JSON="")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("not on the VM", result.stderr)
        self.assertFalse([c for c in self.box.calls() if "deployments" in c])

    def test_rel_ac15_refuses_the_current_release(self) -> None:
        result = self.rollback(self.release, FAKE_CURRENT=f"/home/exedev/atode/releases/{self.release}")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("current", result.stderr)
        self.assertFalse([c for c in self.box.calls() if "deployments" in c])

    def test_rel_ac15_refuses_a_bad_release_name(self) -> None:
        for name in ("", "../x", "0.1.0-6847c117f475; rm -rf /"):
            with self.subTest(name=name):
                result = self.rollback(name)
                self.assertNotEqual(result.returncode, 0)
        self.assertFalse([c for c in self.box.calls() if c.startswith(("ssh", "gh"))])


VM_FAKES = {
    "docker": """#!/bin/sh
echo "docker $* [cwd=$(pwd -P)]" >>"$FAKE_LOG"
case "$(pwd -P)" in *"${FAKE_UP_FAILS:-no-such-release}"*) exit 1 ;; esac
exit 0
""",
    "curl": """#!/bin/sh
echo "curl $*" >>"$FAKE_LOG"
echo "${FAKE_CURL_CODE:-200}"
""",
}


class RollbackOnVmTest(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.root = self.tmp / "atode"
        self.bin = self.tmp / "bin"
        self.bin.mkdir()
        self.log = self.tmp / "calls.log"
        self.log.touch()
        for name, body in VM_FAKES.items():
            (self.bin / name).write_text(body, encoding="utf-8")
            (self.bin / name).chmod(0o755)
        (self.root / "shared").mkdir(parents=True)
        (self.root / "shared" / "smoke-header").write_text("Authorization: Bearer x\n", encoding="utf-8")
        for release in ("0.1.0-6847c117f475", "0.2.0-0123456789ab"):
            (self.root / "releases" / release).mkdir(parents=True)
        (self.root / "current").symlink_to(self.root / "releases" / "0.2.0-0123456789ab")

    def run_vm(self, release: str, **extra: str) -> subprocess.CompletedProcess[str]:
        env = {"PATH": f"{self.bin}:/usr/bin:/bin", "HOME": str(self.tmp), "ATODE_ROOT": str(self.root),
               "ATODE_WAIT_SECONDS": "2", "FAKE_LOG": str(self.log), **extra}
        with (ROOT / "deploy" / "rollback-exe.sh").open("rb") as script:
            return subprocess.run(
                ["sh", "-s", "--", release], stdin=script,
                env=env, capture_output=True, check=False, timeout=60,
            )

    def current(self) -> str:
        return os.readlink(self.root / "current")

    def test_rel_ac15_points_current_at_the_release_and_waits_for_list(self) -> None:
        result = self.run_vm("0.1.0-6847c117f475")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertTrue(self.current().endswith("0.1.0-6847c117f475"))
        log = self.log.read_text(encoding="utf-8")
        self.assertIn("docker compose up --detach --remove-orphans", log)
        self.assertIn("--header @", log)
        self.assertIn('"method":"list"', log)
        self.assertNotIn("Bearer", log)

    def test_rel_ac15_failed_start_goes_back_to_the_previous_release(self) -> None:
        result = self.run_vm("0.1.0-6847c117f475", FAKE_UP_FAILS="0.1.0-6847c117f475")
        self.assertNotEqual(result.returncode, 0)
        self.assertTrue(self.current().endswith("0.2.0-0123456789ab"))

    def test_rel_ac15_an_api_that_never_answers_goes_back(self) -> None:
        result = self.run_vm("0.1.0-6847c117f475", FAKE_CURL_CODE="503")
        self.assertNotEqual(result.returncode, 0)
        self.assertTrue(self.current().endswith("0.2.0-0123456789ab"))

    def test_rel_ac15_refuses_missing_and_current_releases(self) -> None:
        self.assertNotEqual(self.run_vm("0.0.9-0123456789ab").returncode, 0)
        self.assertNotEqual(self.run_vm("0.2.0-0123456789ab").returncode, 0)
        self.assertNotIn("compose up", self.log.read_text(encoding="utf-8"))


if __name__ == "__main__":
    unittest.main()
