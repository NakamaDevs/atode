"""Tests for .github/workflows/main-verify.yml and scripts/main_verify_alert.py (GH-92)."""

from __future__ import annotations

import json
import os
import re
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
WORKFLOW = ROOT / ".github" / "workflows" / "main-verify.yml"
RELEASE = ROOT / ".github" / "workflows" / "release.yml"
ALERT = ROOT / "scripts" / "main_verify_alert.py"

# A fake gh: it logs each call as one JSON line, and answers `issue list`
# with the issue numbers in FAKE_OPEN (space separated).
FAKE_GH = """#!/usr/bin/env python3
import json, os, sys
with open(os.environ["FAKE_LOG"], "a", encoding="utf-8") as log:
    log.write(json.dumps(sys.argv[1:]) + "\\n")
args = sys.argv[1:]
if args[:2] == ["issue", "list"]:
    print("\\n".join(n for n in os.environ.get("FAKE_OPEN", "").split() if n))
elif args[:2] == ["label", "list"]:
    print("\\n".join(os.environ.get("FAKE_LABELS", "").split()))
elif args[:2] == ["issue", "create"]:
    print("https://github.com/NakamaDevs/atode/issues/999")
sys.exit(int(os.environ.get("FAKE_EXIT", "0")))
"""


def job(text: str, name: str) -> str:
    match = re.search(rf"(?ms)^  {name}:\n(.*?)(?=^  [a-z]+:\n|\Z)", text)
    assert match is not None, name
    return match.group(1)


class WorkflowTest(unittest.TestCase):
    def setUp(self) -> None:
        self.text = WORKFLOW.read_text(encoding="utf-8")

    def test_gh92_ac1_runs_a_full_verify_on_each_push_to_main(self) -> None:
        self.assertRegex(self.text, r"(?m)^on:\n  push:\n    branches: \[main\]\n  workflow_dispatch:\n")
        self.assertNotRegex(self.text, r"(?m)^  (pull_request|pull_request_target|schedule|workflow_run):")
        verify = job(self.text, "verify")
        self.assertIn("runs-on: ubuntu-latest", verify)
        self.assertIn("run: mise run verify", verify)

    def test_gh92_ac1_uses_the_setup_of_the_release_verify_job(self) -> None:
        verify = job(self.text, "verify")
        release = job(RELEASE.read_text(encoding="utf-8"), "verify")
        for line in (
            "uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1",
            "fetch-depth: 0",
            "persist-credentials: false",
            "uses: jdx/mise-action@7e2b3c3d1450331892809a84e22e30e3f52c1e92 # v5.5.0",
            "version: 2026.7.17",
            "install_args: actionlint gitleaks python shellcheck http:dart",
            'echo "CHROME_EXECUTABLE=$chrome" >> "$GITHUB_ENV"',
        ):
            with self.subTest(line=line):
                self.assertIn(line, release)
                self.assertIn(line, verify)

    def test_gh92_ac2_keeps_the_permissions_small(self) -> None:
        self.assertRegex(self.text, r"(?m)^permissions:\n  contents: read\n")
        self.assertEqual(len(re.findall(r"issues: write", self.text)), 1)
        self.assertIn("issues: write", job(self.text, "alert"))
        self.assertNotIn("write", job(self.text, "verify"))
        for word in ("contents: write", "packages:", "id-token:", "pull-requests:", "actions: write"):
            self.assertNotIn(word, self.text)
        self.assertNotIn("secrets.", self.text)
        for use in re.findall(r"uses: (\S+)", self.text):
            with self.subTest(use):
                self.assertRegex(use, r"^[\w.-]+/[\w.-]+@[0-9a-f]{40}$")

    def test_gh92_ac3_cancels_no_run_in_progress(self) -> None:
        self.assertRegex(self.text, r"(?m)^concurrency:\n  group: main-verify\n  cancel-in-progress: false\n")

    def test_gh92_ac5_the_alert_job_runs_after_verify_whatever_its_result(self) -> None:
        alert = job(self.text, "alert")
        self.assertIn("needs: verify", alert)
        self.assertIn("if: ${{ !cancelled() }}", alert)
        self.assertIn("python3 scripts/main_verify_alert.py", alert)
        self.assertIn("RESULT: ${{ needs.verify.result }}", alert)
        self.assertIn("GH_TOKEN: ${{ github.token }}", alert)
        self.assertIn("ALERT_ASSIGNEE: hectorddmx", alert)

    def test_gh92_ac9_an_alert_test_fails_the_verify_job_at_once(self) -> None:
        self.assertIn("alert_test:", self.text)
        self.assertIn("type: boolean", self.text)
        verify = job(self.text, "verify")
        step = verify[verify.index("Fail on purpose for an alert test"):]
        self.assertIn("if: inputs.alert_test", step)
        self.assertIn("exit 1", step)
        # The alert test fails before checkout, so it runs no verify.
        self.assertLess(verify.index("Fail on purpose for an alert test"), verify.index("actions/checkout"))
        self.assertIn("ALERT_TEST: ${{ inputs.alert_test }}", job(self.text, "alert"))


class DocsTest(unittest.TestCase):
    def test_gh92_ac4_the_release_guide_explains_the_net(self) -> None:
        text = (ROOT / "docs" / "releasing.md").read_text(encoding="utf-8")
        section = text[text.index("## The check after each push"):]
        self.assertIn("main-verify.yml", section)
        self.assertIn("main verify failed", section)
        self.assertIn("Nobody waits", section)


class AlertTest(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = Path(tempfile.mkdtemp())
        self.bin = self.tmp / "bin"
        self.bin.mkdir()
        (self.bin / "gh").write_text(FAKE_GH, encoding="utf-8")
        (self.bin / "gh").chmod(0o755)
        self.log = self.tmp / "calls.log"
        self.log.touch()

    def run_alert(self, result: str, **extra: str) -> subprocess.CompletedProcess[str]:
        env = {
            **os.environ,
            "PATH": f"{self.bin}:{os.environ['PATH']}",
            "FAKE_LOG": str(self.log),
            "RESULT": result,
            "COMMIT": "0123456789abcdef0123456789abcdef01234567",
            "RUN_URL": "https://github.com/NakamaDevs/atode/actions/runs/42",
            "ALERT_ASSIGNEE": "hectorddmx",
            "ALERT_TEST": "false",
            "FAKE_LABELS": "main-verify",
            **extra,
        }
        return subprocess.run(
            [sys.executable, str(ALERT)], env=env, capture_output=True, text=True, check=False, timeout=30
        )

    def calls(self) -> list[list[str]]:
        return [json.loads(line) for line in self.log.read_text(encoding="utf-8").splitlines()]

    def writes(self) -> list[list[str]]:
        return [c for c in self.calls() if c[:2] not in (["issue", "list"], ["label", "list"])]

    @staticmethod
    def flag(call: list[str], name: str) -> str:
        return call[call.index(name) + 1]

    def test_gh92_ac5_a_failure_opens_one_alert_issue(self) -> None:
        result = self.run_alert("failure")
        self.assertEqual(result.returncode, 0, result.stderr)
        writes = self.writes()
        self.assertEqual(len(writes), 1, writes)
        create = writes[0]
        self.assertEqual(create[:2], ["issue", "create"])
        self.assertEqual(self.flag(create, "--title"), "main verify failed")
        self.assertEqual(self.flag(create, "--label"), "main-verify")
        body = self.flag(create, "--body")
        self.assertIn("0123456789abcdef0123456789abcdef01234567", body)
        self.assertIn("https://github.com/NakamaDevs/atode/actions/runs/42", body)
        self.assertIn("Verify main", body)
        self.assertNotIn("alert test", body.lower())

    def test_gh92_ac5_a_missing_label_is_made_first(self) -> None:
        self.run_alert("failure", FAKE_LABELS="bug")
        writes = self.writes()
        self.assertEqual(writes[0][:3], ["label", "create", "main-verify"])
        self.assertEqual(writes[1][:2], ["issue", "create"])

    def test_gh92_ac6_a_second_failure_adds_a_comment(self) -> None:
        result = self.run_alert("failure", FAKE_OPEN="17")
        self.assertEqual(result.returncode, 0, result.stderr)
        writes = self.writes()
        self.assertEqual(len(writes), 1, writes)
        self.assertEqual(writes[0][:3], ["issue", "comment", "17"])
        body = self.flag(writes[0], "--body")
        self.assertIn("0123456789ab", body)
        self.assertIn("/actions/runs/42", body)

    def test_gh92_ac7_a_pass_closes_the_open_alert(self) -> None:
        result = self.run_alert("success", FAKE_OPEN="17")
        self.assertEqual(result.returncode, 0, result.stderr)
        writes = self.writes()
        self.assertEqual([w[:3] for w in writes], [["issue", "comment", "17"], ["issue", "close", "17"]])
        self.assertIn("passed", self.flag(writes[0], "--body"))

    def test_gh92_ac7_a_pass_with_no_open_alert_writes_nothing(self) -> None:
        self.run_alert("success")
        self.assertEqual(self.writes(), [])

    def test_gh92_ac7_a_cancelled_or_skipped_run_writes_nothing(self) -> None:
        for result in ("cancelled", "skipped"):
            with self.subTest(result=result):
                self.log.write_text("", encoding="utf-8")
                self.assertEqual(self.run_alert(result, FAKE_OPEN="17").returncode, 0)
                self.assertEqual(self.writes(), [])

    def test_gh92_ac8_the_alert_is_assigned_to_the_owner(self) -> None:
        self.run_alert("failure")
        create = self.writes()[0]
        self.assertEqual(self.flag(create, "--assignee"), "hectorddmx")
        self.assertNotIn("--project", create)

    def test_gh92_ac9_an_alert_test_says_so(self) -> None:
        self.run_alert("failure", ALERT_TEST="true")
        body = self.flag(self.writes()[0], "--body")
        self.assertIn("alert test", body.lower())

    def test_gh92_a_failed_gh_call_fails_the_alert_job(self) -> None:
        result = self.run_alert("failure", FAKE_EXIT="1")
        self.assertNotEqual(result.returncode, 0)

    def test_gh92_an_unknown_result_is_refused(self) -> None:
        result = self.run_alert("maybe")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(self.writes(), [])


if __name__ == "__main__":
    unittest.main()
