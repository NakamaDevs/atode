"""Tests for scripts/rate-limit-deployed.sh (M9-AC21 to AC23).

Run with `mise run scripts:test`. The fake `ssh` runs the remote part with
`sh` in a temporary directory. There, a fake `curl` answers like the M9
guard, and a fake `docker` prints the server log lines.
"""

from __future__ import annotations

import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCRIPT = ROOT / "scripts" / "rate-limit-deployed.sh"
VM_IP = "198.51.100.23"
FORGED = "203.0.113.66"

FAKE_SSH = r"""#!/bin/sh
# fake ssh <host> <command>: run the command on "the VM".
echo "ssh $1" >>"$FAKE_LOG"
cd "$FAKE_VM"
exec sh -c "$2"
"""

# Answers like the guard with an IP limit of FAKE_IP_LIMIT, a failure limit
# of 10, and a bot block after 10 rate limited answers. FAKE_MODE changes it.
FAKE_DIG = r"""#!/bin/sh
echo "dig $*" >>"$FAKE_LOG"
[ -n "${FAKE_DIG_EMPTY:-}" ] || echo 192.0.2.80
"""

# On the VM the public name resolves to the VM's private address, where
# nothing listens on 443 (2026-12-08). The fake refuses to connect unless
# --resolve sends the request to the public address from the fake dig.
FAKE_CURL = r"""#!/bin/sh
auth=no write= resolve= post=no
while [ $# -gt 0 ]; do
  case $1 in
    --resolve) resolve=$2; shift ;;
    --header|-H) case $2 in [Aa]uthorization:*) auth=yes ;; esac; shift ;;
    --write-out|-w) write=$2; shift ;;
    --data) post=yes; shift ;;
    --output|-o|--max-time|-D|--dump-header) shift ;;
  esac
  shift
done
if [ "$resolve" != "atode.nakamadevs.com:443:192.0.2.80" ]; then
  case $write in *header*) printf '000 \n' ;; *) printf '000 ' ;; esac
  exit 7
fi
echo x >>"$FAKE_STATE/all"
n=$(wc -l <"$FAKE_STATE/all" | tr -d ' ')
# GET /livez answers 200, POST /link with no valid token 401.
if [ "$post" = yes ]; then code=401; else code=200; fi
retry=
if [ "${FAKE_MODE:-}" = blocked ]; then
  code=403 retry=420
elif [ "${FAKE_MODE:-}" = locked ] && [ "$post" = no ]; then
  code=429 retry=300
elif [ "${FAKE_MODE:-}" = proxy ] && [ "$auth" = yes ] && [ ! -e "$FAKE_STATE/proxy" ]; then
  # The exe.dev proxy refuses a POST with its own 429, which has no
  # Retry-After and never reaches the server.
  touch "$FAKE_STATE/proxy"; code=429
elif [ "${FAKE_MODE:-}" = never ]; then
  :
elif [ "${FAKE_MODE:-}" = early ] && [ "$auth" = yes ] && [ ! -e "$FAKE_STATE/early" ]; then
  touch "$FAKE_STATE/early"; code=403 retry=500
elif [ "$auth" = yes ]; then
  echo x >>"$FAKE_STATE/auth"
  a=$(wc -l <"$FAKE_STATE/auth" | tr -d ' ')
  if [ "$a" -gt 10 ]; then code=429 retry=580; echo x >>"$FAKE_STATE/limited"; fi
elif [ "$n" -gt "$FAKE_IP_LIMIT" ]; then
  echo x >>"$FAKE_STATE/limited"
  l=$(wc -l <"$FAKE_STATE/limited" | tr -d ' ')
  if [ "$l" -gt 10 ]; then code=403 retry=500; else code=429 retry=30; fi
fi
case $write in
  *header*) printf '%s %s\n' "$code" "$retry" ;;
  *) printf '%s' "$code" ;;
esac
"""

FAKE_SLEEP = r"""#!/bin/sh
echo "sleep $*" >>"$FAKE_LOG"
"""

FAKE_DOCKER = r"""#!/bin/sh
echo "docker $*" >>"$FAKE_LOG"
ip=${FAKE_LOG_IP:-198.51.100.23}
echo 'INFO a normal Serverpod line'
echo '{"event":"rate_limited","ip":"'"$ip"'","scope":"auth","retryAfter":590}'
echo '{"event":"rate_limited","ip":"'"$ip"'","scope":"ip","retryAfter":31}'
echo '{"event":"bot_score","ip":"'"$ip"'","score":10,"signals":{"auth_failure":10}}'
echo '{"event":"bot_blocked","ip":"'"$ip"'","scope":"bot","retryAfter":500,"score":52}'
"""


class RateLimitDeployedTest(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.tmp)
        self.bin = self.tmp / "bin"
        self.bin.mkdir()
        for name, body in (
            ("ssh", FAKE_SSH), ("curl", FAKE_CURL), ("docker", FAKE_DOCKER), ("dig", FAKE_DIG), ("sleep", FAKE_SLEEP),
        ):
            path = self.bin / name
            path.write_text(body, encoding="utf-8")
            path.chmod(0o755)
        self.vm = self.tmp / "vm"
        (self.vm / "atode" / "current").mkdir(parents=True)
        self.state = self.tmp / "state"
        self.state.mkdir()
        self.evidence = self.tmp / "evidence"
        self.log = self.tmp / "log"
        self.log.touch()

    def run_script(self, **env: str) -> subprocess.CompletedProcess[str]:
        base = {
            "PATH": f"{self.bin}:{os.environ['PATH']}",
            # A test that runs git: no GIT_* variable and a temporary HOME.
            "HOME": str(self.tmp),
            "FAKE_LOG": str(self.log),
            "FAKE_VM": str(self.vm),
            "FAKE_STATE": str(self.state),
            "FAKE_IP_LIMIT": "25",
            "ATODE_EVIDENCE_DIR": str(self.evidence),
            "ATODE_RATE_BURST": "34",
            "ATODE_RATE_PARALLEL": "4",
        }
        return subprocess.run(
            ["sh", str(SCRIPT)],
            capture_output=True, text=True, check=False, cwd=self.tmp,
            env={**base, **env},
        )

    def output(self) -> str:
        return (self.evidence / "rate-limit-deployed-output.txt").read_text(encoding="utf-8")

    def test_M9_AC21_to_AC23_pass_and_write_the_evidence(self) -> None:
        result = self.run_script()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        out = self.output()
        self.assertIn("PASS the first 10 wrong tokens get 401", out)
        self.assertIn("PASS later wrong tokens get 429 with Retry-After", out)
        self.assertIn("PASS the burst gets 429 with Retry-After", out)
        self.assertIn(
            "PASS the M9 log lines show the client IP <client-ip>, which matched "
            "the caller", out)
        self.assertIn('"scope":"ip"', out)
        self.assertNotIn(FORGED + '"', out.split("LOG", 1)[1] if "LOG" in out else "")
        self.assertIn("Rate limit check passed.", out)

    def test_GH31_the_output_names_no_ip_address(self) -> None:
        # The repository is public, and the client IP can be a person's.
        result = self.run_script()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        out = self.output()
        for address in (VM_IP, FORGED, "192.0.2.80"):
            with self.subTest(address):
                self.assertNotIn(address, out)
                self.assertNotIn(address, result.stdout)
        self.assertIn('"ip":"<client-ip>"', out)
        self.assertIn("resolves to <proxy-ip>", out)
        self.assertIn(result.stdout.strip(), out)

    def test_GH31_a_failed_run_names_no_ip_address(self) -> None:
        result = self.run_script(FAKE_MODE="locked")
        self.assertEqual(result.returncode, 1)
        self.assertNotIn("192.0.2.80", self.output() + result.stdout)

    def test_M9_AC21_the_burst_is_GET_and_stays_under_the_bot_block(self) -> None:
        # One at a time: the fake counts requests in a file, and parallel
        # requests can read the same count, so exact counts need no race.
        self.run_script(ATODE_RATE_PARALLEL="1")
        out = self.output()
        # One probe and 34 burst requests with a fake IP limit of 25: 10 answers
        # over the limit, and the fake blocks only after 10.
        self.assertIn("BURST 10 429 retry", out)
        self.assertNotIn(" 403 ", out.split("BURST", 1)[1])
        self.assertIn("sleep 31", self.log.read_text(encoding="utf-8"))

    def test_M9_AC22_a_proxy_429_sends_the_wrong_token_again(self) -> None:
        result = self.run_script(FAKE_MODE="proxy")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("PASS the first 10 wrong tokens get 401", self.output())

    def test_M9_AC21_a_probe_with_429_says_wait_and_sends_nothing_more(self) -> None:
        result = self.run_script(FAKE_MODE="locked")
        self.assertEqual(result.returncode, 1)
        out = self.output()
        self.assertIn("FAIL the VM address is still limited from an earlier run; wait 300 s", out)
        self.assertEqual((self.state / "all").read_text(encoding="utf-8").count("x"), 1)

    def test_M9_AC21_to_AC23_use_one_ssh_session(self) -> None:
        self.run_script()
        ssh = [line for line in self.log.read_text(encoding="utf-8").splitlines() if line.startswith("ssh ")]
        self.assertEqual(ssh, ["ssh atode-hdd.exe.xyz"])

    def test_M9_AC21_no_public_address_fails_before_any_request(self) -> None:
        result = self.run_script(FAKE_DIG_EMPTY="1")
        self.assertEqual(result.returncode, 1)
        self.assertIn("FAIL no public address for atode.nakamadevs.com", self.output())
        self.assertFalse((self.state / "all").exists())
        self.assertNotIn("ssh ", self.log.read_text(encoding="utf-8"))

    def test_M9_AC21_a_burst_with_no_429_fails(self) -> None:
        result = self.run_script(FAKE_MODE="never")
        self.assertEqual(result.returncode, 1)
        self.assertIn("FAIL the burst gets 429 with Retry-After", self.output())
        self.assertIn("FAIL later wrong tokens get 429 with Retry-After", self.output())

    def test_M9_AC22_an_early_wrong_token_that_is_not_401_fails(self) -> None:
        result = self.run_script(FAKE_MODE="early")
        self.assertEqual(result.returncode, 1)
        self.assertIn("FAIL the first 10 wrong tokens get 401", self.output())

    def test_M9_AC21_a_vm_address_still_blocked_says_so_and_sends_nothing_more(self) -> None:
        result = self.run_script(FAKE_MODE="blocked")
        self.assertEqual(result.returncode, 1)
        out = self.output()
        self.assertIn("FAIL the VM address is still limited from an earlier run; wait 420 s", out)
        self.assertNotIn("wrong tokens get 401", out)
        calls = (self.state / "all").read_text(encoding="utf-8").count("x")
        self.assertEqual(calls, 1)

    def test_M9_AC23_a_log_with_the_forged_address_fails(self) -> None:
        result = self.run_script(FAKE_LOG_IP=FORGED)
        self.assertEqual(result.returncode, 1)
        self.assertIn("FAIL the M9 log lines show", self.output())

    def test_M9_AC23_a_log_with_the_docker_gateway_fails(self) -> None:
        result = self.run_script(FAKE_LOG_IP="172.18.0.1")
        self.assertEqual(result.returncode, 1)
        self.assertIn("FAIL the M9 log lines show", self.output())

    def test_M9_AC21_the_mise_task_runs_the_script(self) -> None:
        text = (ROOT / "mise.toml").read_text(encoding="utf-8")
        self.assertIn('[tasks."e2e:rate-limit:deployed"]', text)
        self.assertIn('run = "scripts/rate-limit-deployed.sh"', text)


if __name__ == "__main__":
    unittest.main()
