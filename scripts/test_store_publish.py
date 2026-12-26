"""Tests for scripts/store_publish.py and store-publish.yml (GH-127).

Every HTTP call goes to a stub. The tests use no network and no credential.
"""

from __future__ import annotations

import contextlib
import io
import json
import os
import re
import subprocess
import tempfile
import unittest
import urllib.error
import urllib.request
from email.message import Message
from pathlib import Path
from unittest import mock

import extension_store as es
import store_publish as sp
from test_extension_build import MANIFEST
from test_extension_store import REASONS, good_files, make_zip

ROOT = Path(__file__).resolve().parent.parent
WORKFLOW = ROOT / ".github" / "workflows" / "store-publish.yml"
RELEASE = ROOT / ".github" / "workflows" / "release.yml"
TAG = "chrome-extension-v0.1.0"
MAIN = "refs/heads/main"
ITEM = f"publishers/pub-1/items/{sp.ITEM_ID}"
STORE = "https://chromewebstore.googleapis.com"
FETCH = ("GET", f"{STORE}/v2/{ITEM}:fetchStatus")
CANCEL = ("POST", f"{STORE}/v2/{ITEM}:cancelSubmission")
UPLOAD = ("POST", f"{STORE}/upload/v2/{ITEM}:upload")
PUBLISH = ("POST", f"{STORE}/v2/{ITEM}:publish")
PROVIDER = "projects/42/locations/global/workloadIdentityPools/github/providers/atode-store"
ACCOUNT = "publish@example.iam.gserviceaccount.com"
ENVIRONMENT = {
    "CHROME_WEB_STORE_PUBLISHER_ID": "pub-1",
    "CHROME_WEB_STORE_WIF_PROVIDER": PROVIDER,
    "CHROME_WEB_STORE_SERVICE_ACCOUNT": ACCOUNT,
    "ACTIONS_ID_TOKEN_REQUEST_URL": "https://github.example/token?api-version=2",
    "ACTIONS_ID_TOKEN_REQUEST_TOKEN": "stub-request",
}


def revision(state: str, version: str = "0.1.0") -> dict:
    return {"state": state, "distributionChannels": [{"deployPercentage": 100, "crxVersion": version}]}


class Stub:
    """Answers each call from a script of (status, JSON) and records the calls."""

    def __init__(self, *answers: tuple[int, object]) -> None:
        self.answers = list(answers)
        self.calls: list[tuple[str, str, dict[str, str], bytes | None]] = []

    def __call__(self, method: str, url: str, headers: dict[str, str], body: bytes | None) -> tuple[int, bytes]:
        self.calls.append((method, url, headers, body))
        if not self.answers:
            raise AssertionError(f"unexpected call: {method} {url}")
        status, answer = self.answers.pop(0)
        return status, answer if isinstance(answer, bytes) else json.dumps(answer).encode()

    @property
    def lines(self) -> list[tuple[str, str]]:
        return [(method, url) for method, url, _, _ in self.calls]


class Release:
    """A temporary Git repository with a release tag, and the downloaded files."""

    def __init__(self, root: Path) -> None:
        self.root = root / "repo"
        self.files = root / "files"
        self.files.mkdir()
        self.write("apps/chrome_extension/web/manifest.json", json.dumps({**MANIFEST, "key": "MIIB"}))
        self.write("apps/chrome_extension/store/permissions.json", json.dumps(REASONS))
        self.write(f"evidence/{TAG}/NOTES.md", "## Evidence\n")
        self.git("init", "-q", "-b", "main")
        self.commit()
        self.git("tag", TAG)
        self.zip(good_files())

    def write(self, name: str, text: str) -> None:
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")

    def git(self, *args: str) -> None:
        # No global or system configuration: no signing and no hooks.
        environment = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
        environment |= {"GIT_CONFIG_GLOBAL": os.devnull, "GIT_CONFIG_NOSYSTEM": "1"}
        subprocess.run(
            ["git", "-c", "user.name=t", "-c", "user.email=t@example.com", *args],
            cwd=self.root, env=environment, check=True, capture_output=True,
        )

    def commit(self) -> None:
        self.git("add", "-A")
        self.git("commit", "-q", "--allow-empty", "-m", "x")

    def zip(self, files: dict) -> None:
        archive = make_zip(self.files, files)
        (self.files / "SHA256SUMS").write_text(
            f"{'0' * 64}  atode-chrome-extension-0.1.0.zip\n" + es.sha256sums([archive]), encoding="utf-8"
        )

    def check(self, tag: str = TAG, ref: str = MAIN) -> list[str]:
        return sp.check_release(self.root, self.files, tag, ref)


class ReleaseCase(unittest.TestCase):
    def setUp(self) -> None:
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.release = Release(Path(folder.name))

    def assertFlags(self, errors: list[str], text: str) -> None:
        self.assertTrue(any(text in e for e in errors), errors)


class CheckTest(ReleaseCase):
    def test_gh127_ac2_a_good_release_passes(self) -> None:
        self.assertEqual(self.release.check(), [])

    def test_gh127_ac1_only_main(self) -> None:
        self.assertFlags(self.release.check(ref="refs/heads/other"), "main")

    def test_gh127_ac1_only_a_chrome_extension_tag(self) -> None:
        for tag in ("server-v0.1.0", "chrome-extension-v1", "chrome-extension-v0.1.0\n", "--help", ""):
            with self.subTest(tag=tag):
                self.assertFlags(self.release.check(tag=tag), "is not a chrome-extension-v")

    def test_gh127_ac2_the_tag_must_exist(self) -> None:
        self.assertFlags(self.release.check(tag="chrome-extension-v9.9.9"), "does not exist")

    def test_gh127_ac2_the_tag_must_be_in_the_history_of_main(self) -> None:
        self.release.git("checkout", "-q", "-b", "side")
        self.release.commit()
        self.release.git("tag", "-f", TAG)
        self.release.git("checkout", "-q", "main")
        self.assertFlags(self.release.check(), "history of main")

    def test_gh127_ac2_the_evidence_must_be_at_the_tag(self) -> None:
        self.release.git("rm", "-q", "-r", "evidence")
        self.release.commit()
        self.release.git("tag", "-f", TAG)
        self.assertFlags(self.release.check(), f"evidence/{TAG}/NOTES.md")

    def test_gh127_ac2_a_missing_file_is_a_problem(self) -> None:
        (self.release.files / "SHA256SUMS").unlink()
        self.assertFlags(self.release.check(), "SHA256SUMS")

    def test_gh127_ac2_a_wrong_sum_stops(self) -> None:
        archive = self.release.files / es.store_zip_name("0.1.0")
        archive.write_bytes(archive.read_bytes() + b"x")
        self.assertFlags(self.release.check(), "does not match its SHA-256")

    def test_gh127_ac2_the_sums_must_name_the_zip_one_time(self) -> None:
        sums = self.release.files / "SHA256SUMS"
        line = sums.read_text().splitlines()[1]
        for text in ("", f"{line}\n{line}\n"):
            with self.subTest(text=text):
                sums.write_text(text)
                self.assertFlags(self.release.check(), "exactly one line")

    def test_gh127_ac2_a_manifest_key_stops(self) -> None:
        self.release.zip(good_files({**MANIFEST, "key": "MIIB"}))
        self.assertFlags(self.release.check(), "has a key")

    def test_gh127_ac2_another_version_stops(self) -> None:
        self.release.zip(good_files({**MANIFEST, "version": "0.2.0"}))
        self.assertFlags(self.release.check(), "version")

    def test_gh127_ac2_other_permissions_stop(self) -> None:
        for permissions in (MANIFEST["permissions"][:-1], [*MANIFEST["permissions"], "cookies"]):
            with self.subTest(permissions=permissions):
                self.release.zip(good_files({**MANIFEST, "permissions": permissions}))
                self.assertFlags(self.release.check(), "ermission")

    def test_gh127_ac2_the_permissions_come_from_the_tag_not_from_main(self) -> None:
        self.release.write("apps/chrome_extension/store/permissions.json", json.dumps({**REASONS, "permissions": {}}))
        self.release.commit()
        self.assertEqual(self.release.check(), [])

    def test_gh127_ac2_the_manifest_must_be_the_one_of_the_tag(self) -> None:
        self.release.zip(good_files({**MANIFEST, "description": "Other"}))
        self.assertFlags(self.release.check(), "differs from")

    def test_gh127_ac2_a_permission_needs_a_static_call(self) -> None:
        self.release.zip({**good_files(), "background.dart.js": "//"})
        self.assertFlags(self.release.check(), "chrome.storage")

    def test_gh127_ac2_the_git_variables_of_a_hook_do_not_change_the_repository(self) -> None:
        # The decoy has the same tag without evidence, and a tag that the release does not have.
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        decoy = Release(Path(folder.name))
        decoy.git("rm", "-q", "-r", "evidence")
        decoy.commit()
        decoy.git("tag", "-f", TAG)
        decoy.git("tag", "chrome-extension-v0.1.1")

        def content() -> dict[str, bytes]:
            return {str(f.relative_to(decoy.root)): f.read_bytes() for f in decoy.root.rglob("*") if f.is_file()}

        before = content()
        hook = {
            "GIT_DIR": str(decoy.root / ".git"),
            "GIT_WORK_TREE": str(decoy.root),
            "GIT_INDEX_FILE": str(decoy.root / ".git" / "index"),
        }
        with mock.patch.dict(os.environ, hook):
            self.assertEqual(self.release.check(), [])
            self.assertFlags(self.release.check(tag="chrome-extension-v0.1.1"), "does not exist")
        self.assertEqual(content(), before)


class StoreCase(unittest.TestCase):
    def run_publish(self, *answers: tuple[int, object], staged: bool = False, cancel: bool = False) -> tuple[Stub, str]:
        stub = Stub(*answers)
        out = io.StringIO()
        self.stub, self.out = stub, out
        with contextlib.redirect_stdout(out):
            sp.publish(
                sp.StoreClient(stub, "stub-access", "pub-1"), "0.1.0", b"ZIP",
                "STAGED_PUBLISH" if staged else "DEFAULT_PUBLISH", cancel, sleep=lambda _: None,
            )
        return stub, out.getvalue()

    def assertStops(self, text: str, *answers: tuple[int, object], **options: bool) -> None:
        with self.assertRaisesRegex(sp.StoreError, text):
            self.run_publish(*answers, **options)


UPLOADED = (200, {"uploadState": "SUCCEEDED", "crxVersion": "0.1.0"})
SUBMITTED = (200, {"state": "PENDING_REVIEW"})
IN_REVIEW = (200, {"submittedItemRevisionStatus": revision("PENDING_REVIEW")})


class PublishTest(StoreCase):
    def test_gh127_ac3_uploads_then_submits_and_reports(self) -> None:
        stub, out = self.run_publish((200, {}), UPLOADED, SUBMITTED, IN_REVIEW)
        self.assertEqual(stub.lines, [FETCH, UPLOAD, PUBLISH, FETCH])
        self.assertEqual(stub.calls[1][3], b"ZIP")
        self.assertEqual(stub.calls[1][2]["Content-Type"], "application/zip")
        self.assertTrue(all(c[2]["Authorization"] == "Bearer stub-access" for c in stub.calls))
        self.assertIn("SUCCEEDED", out)
        self.assertIn("PENDING_REVIEW", out)

    def test_gh127_ac6_the_publish_type_goes_to_the_api(self) -> None:
        for staged, value in ((False, "DEFAULT_PUBLISH"), (True, "STAGED_PUBLISH")):
            with self.subTest(value=value):
                stub, _ = self.run_publish((200, {}), UPLOADED, SUBMITTED, IN_REVIEW, staged=staged)
                self.assertEqual(json.loads(stub.calls[2][3] or b""), {"publishType": value, "skipReview": False})

    def test_gh127_ac3_waits_for_an_upload_in_progress(self) -> None:
        for name in ("IN_PROGRESS", "UPLOAD_IN_PROGRESS"):
            with self.subTest(name=name):
                stub, _ = self.run_publish(
                    (200, {}), (200, {"uploadState": name}), (200, {"lastAsyncUploadState": "IN_PROGRESS"}),
                    (200, {"lastAsyncUploadState": "SUCCEEDED"}), SUBMITTED, IN_REVIEW,
                )
                self.assertEqual(stub.lines, [FETCH, UPLOAD, FETCH, FETCH, PUBLISH, FETCH])

    def test_gh127_ac3_an_upload_that_never_ends_stops(self) -> None:
        waits = [(200, {"lastAsyncUploadState": "IN_PROGRESS"})] * 200
        self.assertStops("did not finish", (200, {}), (200, {"uploadState": "IN_PROGRESS"}), *waits)
        self.assertNotIn(PUBLISH, self.stub.lines)

    def test_gh127_ac3_a_failed_upload_stops_before_the_submission(self) -> None:
        for state in ("FAILED", "NOT_FOUND", "UPLOAD_STATE_UNSPECIFIED", "NEW_STATE", None):
            with self.subTest(state=state):
                self.assertStops("upload", (200, {}), (200, {"uploadState": state}))
                self.assertEqual(self.stub.lines, [FETCH, UPLOAD])

    def test_gh127_ac3_the_store_must_read_the_same_version(self) -> None:
        self.assertStops("0.0.9", (200, {}), (200, {"uploadState": "SUCCEEDED", "crxVersion": "0.0.9"}))

    def test_gh127_ac3_an_http_error_stops_with_its_reason(self) -> None:
        error = {"error": {"status": "FAILED_PRECONDITION", "message": "No listing.\n::error::x"}}
        self.assertStops(r"HTTP 400.*No listing\. ::error::x", (200, {}), UPLOADED, (400, error))

    def test_gh127_ac3_an_answer_that_is_not_json_stops(self) -> None:
        for answer in (b"<html>", b"[]"):
            with self.subTest(answer=answer):
                self.assertStops("JSON", (200, answer))

    def test_gh127_ac3_a_bad_state_after_the_submission_stops(self) -> None:
        for state in ("REJECTED", "CANCELLED", "ITEM_STATE_UNSPECIFIED", "NEW_STATE"):
            with self.subTest(state=state):
                self.assertStops(state, (200, {}), UPLOADED, (200, {"state": state}))

    def test_gh127_ac3_the_final_status_must_show_the_version(self) -> None:
        old = (200, {"submittedItemRevisionStatus": revision("PENDING_REVIEW", "0.0.9")})
        self.assertStops("does not show version 0.1.0", (200, {}), UPLOADED, SUBMITTED, *[old] * 50)

    def test_gh127_ac3_a_version_that_is_published_at_once_passes(self) -> None:
        done = (200, {"publishedItemRevisionStatus": revision("PUBLISHED")})
        _, out = self.run_publish((200, {}), UPLOADED, (200, {"state": "PUBLISHED"}), done)
        self.assertIn("PUBLISHED", out)

    def test_gh127_ac3_warnings_are_reported(self) -> None:
        warned = {"state": "PENDING_REVIEW", "warningInfo": {"warnings": [{"reason": "R1", "description": "Slow\nreview"}]}}
        _, out = self.run_publish((200, {}), UPLOADED, (200, warned), IN_REVIEW)
        self.assertIn("R1: Slow review", out)


class InReviewTest(StoreCase):
    old = (200, {"submittedItemRevisionStatus": revision("PENDING_REVIEW", "0.0.9")})

    def test_gh127_ac4_a_submission_in_review_stops_the_run(self) -> None:
        self.assertStops("0.0.9.*cancel_pending_review", self.old)
        self.assertEqual(self.stub.lines, [FETCH])

    def test_gh127_ac4_the_input_cancels_it_before_the_upload(self) -> None:
        gone = (200, {"submittedItemRevisionStatus": revision("CANCELLED", "0.0.9")})
        stub, _ = self.run_publish(self.old, (200, b""), self.old, gone, UPLOADED, SUBMITTED, IN_REVIEW, cancel=True)
        self.assertEqual(stub.lines, [FETCH, CANCEL, FETCH, FETCH, UPLOAD, PUBLISH, FETCH])

    def test_gh127_ac4_a_cancel_that_never_ends_stops_before_the_upload(self) -> None:
        self.assertStops("still in review", self.old, (200, {}), *[self.old] * 200, cancel=True)
        self.assertNotIn(UPLOAD, self.stub.lines)

    def test_gh127_ac4_a_review_that_ends_during_the_cancel_is_checked_again(self) -> None:
        staged = (200, {"submittedItemRevisionStatus": revision("STAGED", "0.0.9")})
        self.assertStops("STAGED", self.old, (200, {}), staged, cancel=True)
        self.assertNotIn(UPLOAD, self.stub.lines)

    def test_gh127_ac4_the_same_version_in_review_is_never_cancelled(self) -> None:
        self.assertStops("0.1.0 is already", IN_REVIEW, cancel=True)
        self.assertEqual(self.stub.lines, [FETCH])

    def test_gh127_ac4_staged_and_unknown_states_stop_also_with_the_input(self) -> None:
        for state in ("STAGED", "ITEM_STATE_UNSPECIFIED", "NEW_STATE"):
            with self.subTest(state=state):
                self.assertStops(state, (200, {"submittedItemRevisionStatus": revision(state, "0.0.9")}), cancel=True)
                self.assertEqual(self.stub.lines, [FETCH])

    def test_gh127_ac4_no_cancel_when_nothing_is_in_review(self) -> None:
        for state in ("REJECTED", "CANCELLED"):
            with self.subTest(state=state):
                before = (200, {"submittedItemRevisionStatus": revision(state, "0.0.9")})
                stub, _ = self.run_publish(before, UPLOADED, SUBMITTED, IN_REVIEW, cancel=True)
                self.assertNotIn(CANCEL, stub.lines)

    def test_gh127_ac4_a_taken_down_item_stops(self) -> None:
        self.assertStops("taken down", (200, {"takenDown": True}))

    def test_gh127_ac4_a_warned_item_continues_with_a_warning(self) -> None:
        _, out = self.run_publish((200, {"warned": True}), UPLOADED, SUBMITTED, IN_REVIEW)
        self.assertIn("::warning::", out)

    def test_gh127_ac3_an_equal_or_newer_published_version_stops(self) -> None:
        for version in ("0.1.0", "0.1.0.1", "0.10.0"):
            with self.subTest(version=version):
                self.assertStops("published", (200, {"publishedItemRevisionStatus": revision("PUBLISHED", version)}))
                self.assertEqual(self.stub.lines, [FETCH])


SIGN_IN = [
    (200, {"value": "stub-github"}),
    (200, {"access_token": "stub-federated"}),
    (200, {"accessToken": "stub-access"}),
]


class SignInTest(unittest.TestCase):
    def test_gh127_ac5_exchanges_the_github_token_for_the_smallest_scope(self) -> None:
        stub = Stub(*SIGN_IN)
        self.assertEqual(sp.access_token(stub, ENVIRONMENT), "stub-access")
        github, sts, account = stub.calls
        self.assertEqual(github[0], "GET")
        self.assertEqual(
            github[1],
            "https://github.example/token?api-version=2&audience="
            "https%3A%2F%2Fiam.googleapis.com%2Fprojects%2F42%2Flocations%2Fglobal"
            "%2FworkloadIdentityPools%2Fgithub%2Fproviders%2Fatode-store",
        )
        self.assertEqual(github[2]["Authorization"], "Bearer stub-request")
        self.assertEqual(sts[:2], ("POST", "https://sts.googleapis.com/v1/token"))
        self.assertNotIn("Authorization", sts[2])
        self.assertEqual(
            json.loads(sts[3]),
            {
                "grantType": "urn:ietf:params:oauth:grant-type:token-exchange",
                "audience": f"//iam.googleapis.com/{PROVIDER}",
                "scope": "https://www.googleapis.com/auth/iam",
                "requestedTokenType": "urn:ietf:params:oauth:token-type:access_token",
                "subjectToken": "stub-github",
                "subjectTokenType": "urn:ietf:params:oauth:token-type:jwt",
            },
        )
        self.assertEqual(
            account[1],
            f"https://iamcredentials.googleapis.com/v1/projects/-/serviceAccounts/{ACCOUNT}:generateAccessToken",
        )
        self.assertEqual(account[2]["Authorization"], "Bearer stub-federated")
        self.assertEqual(
            json.loads(account[3]),
            {"scope": ["https://www.googleapis.com/auth/chromewebstore"], "lifetime": "1800s"},
        )

    def test_gh127_ac5_a_missing_or_bad_value_is_named_without_its_value(self) -> None:
        bad = {
            "CHROME_WEB_STORE_PUBLISHER_ID": "a/b?c",
            "CHROME_WEB_STORE_WIF_PROVIDER": "https://evil.example/x",
            "CHROME_WEB_STORE_SERVICE_ACCOUNT": "x/../y",
        }
        for name in ENVIRONMENT:
            for value in ("", *([bad[name]] if name in bad else [])):
                with self.subTest(name=name, value=value):
                    with self.assertRaises(sp.StoreError) as caught:
                        sp.settings({**ENVIRONMENT, name: value})
                    self.assertIn(name, str(caught.exception))
                    if value:
                        self.assertNotIn(value, str(caught.exception))

    def test_gh127_ac5_a_missing_token_stops(self) -> None:
        for index in range(3):
            with self.subTest(index=index):
                with self.assertRaises(sp.StoreError):
                    sp.access_token(Stub(*SIGN_IN[:index], (200, {})), ENVIRONMENT)


class CommandTest(ReleaseCase):
    def run_main(self, stub: Stub, *extra: str, command: str = "publish") -> tuple[int, str]:
        out = io.StringIO()
        arguments = [command, "--tag", TAG, "--ref", MAIN, "--dir", str(self.release.files), *extra]
        with (
            mock.patch.object(sp, "ROOT", self.release.root),
            mock.patch.object(sp, "send", stub),
            mock.patch.object(sp.time, "sleep"),
            mock.patch.dict(os.environ, ENVIRONMENT),
            contextlib.redirect_stdout(out),
            contextlib.redirect_stderr(out),
        ):
            return sp.main(arguments), out.getvalue()

    def test_gh127_ac2_a_failed_check_sends_no_request(self) -> None:
        self.release.zip(good_files({**MANIFEST, "key": "MIIB"}))
        stub = Stub()
        status, out = self.run_main(stub)
        self.assertEqual((status, stub.calls), (1, []))
        self.assertIn("has a key", out)

    def test_gh127_ac2_the_check_command_sends_no_request(self) -> None:
        stub = Stub()
        self.assertEqual(self.run_main(stub, command="check")[0], 0)
        self.assertEqual(stub.calls, [])

    def test_gh127_ac3_ac5_a_full_run_prints_no_secret(self) -> None:
        stub = Stub(*SIGN_IN, (200, {}), UPLOADED, SUBMITTED, IN_REVIEW)
        status, out = self.run_main(stub, "--publish-type", "staged", "--cancel-pending-review", "false")
        self.assertEqual(status, 0, out)
        self.assertEqual(stub.calls[4][3], (self.release.files / es.store_zip_name("0.1.0")).read_bytes())
        self.assertEqual(json.loads(stub.calls[5][3])["publishType"], "STAGED_PUBLISH")
        for value in (*ENVIRONMENT.values(), "stub-github", "stub-federated", "stub-access"):
            self.assertNotIn(value, out)

    def test_gh127_ac3_a_store_error_gives_exit_code_1(self) -> None:
        status, out = self.run_main(Stub(*SIGN_IN, (403, {"error": {"message": "Denied."}})))
        self.assertEqual(status, 1)
        self.assertIn("Denied.", out)


class SendTest(unittest.TestCase):
    def test_gh127_ac5_a_redirect_is_not_followed(self) -> None:
        request = urllib.request.Request("https://example.com/")
        self.assertIsNone(sp._NoRedirect().redirect_request(request, None, 302, "", Message(), "https://evil.example/"))

    def test_gh127_ac3_an_http_error_is_an_answer(self) -> None:
        error = urllib.error.HTTPError("https://example.com/", 409, "", Message(), io.BytesIO(b"{}"))
        with mock.patch.object(sp._OPENER, "open", side_effect=error):
            self.assertEqual(sp.send("GET", "https://example.com/", {}, None), (409, b"{}"))

    def test_gh127_ac3_a_lost_connection_says_that_the_result_is_not_known(self) -> None:
        for error in (urllib.error.URLError("x"), TimeoutError()):
            with self.subTest(error=error), mock.patch.object(sp._OPENER, "open", side_effect=error):
                with self.assertRaisesRegex(sp.StoreError, "not known"):
                    sp.send("POST", "https://example.com/", {}, b"")


class WorkflowTest(unittest.TestCase):
    def setUp(self) -> None:
        self.text = WORKFLOW.read_text(encoding="utf-8")
        self.check, self.publish = self.text.split("\n  publish:\n")

    def test_gh127_ac1_only_by_hand(self) -> None:
        self.assertRegex(self.text, r"(?m)^on:\n  workflow_dispatch:\n    inputs:\n")
        self.assertNotRegex(self.text, r"(?m)^  (push|pull_request|pull_request_target|schedule|workflow_run|release):")
        self.assertEqual(self.text.count('--ref "$GITHUB_REF"'), 2)
        self.assertEqual(re.findall(r"runs-on: (\S+)", self.text), ["ubuntu-latest"] * 2)

    def test_gh127_the_deployment_links_to_the_store_listing(self) -> None:
        url = f"https://chromewebstore.google.com/detail/atode/{sp.ITEM_ID}"
        self.assertIn(f"      name: chrome-web-store\n      url: {url}\n", self.publish)

    def test_gh127_ac5_only_the_publish_job_has_the_environment_and_the_token(self) -> None:
        self.assertRegex(self.text, r"(?m)^permissions:\n  contents: read\n")
        self.assertIn("    needs: check\n", self.publish)
        self.assertIn("    environment:\n      name: chrome-web-store\n", self.publish)
        self.assertNotIn("environment:", self.check)
        self.assertIn("    permissions:\n      contents: read\n      id-token: write\n", self.publish)
        self.assertEqual(re.findall(r"[\w-]+: write", self.text), ["id-token: write"])
        for word in ("environment:", "secrets.", "id-token"):
            self.assertNotIn(word, self.check)

    def test_gh127_ac5_the_secrets_are_the_ones_of_the_spec(self) -> None:
        names = [name for name in ENVIRONMENT if name.startswith("CHROME_")]
        self.assertEqual(sorted(re.findall(r"secrets\.(\w+)", self.text)), sorted(names))

    def test_gh127_ac5_the_action_pins_are_those_of_the_release(self) -> None:
        uses = re.findall(r"uses: (.+)", self.text)
        self.assertTrue(uses)
        for use in uses:
            with self.subTest(use):
                self.assertRegex(use, r"^[\w.-]+/[\w.-]+@[0-9a-f]{40} # v")
                self.assertIn(use, RELEASE.read_text(encoding="utf-8"))

    def test_gh127_ac1_no_input_goes_into_a_shell_line(self) -> None:
        for line in self.text.splitlines():
            if "${{ inputs." in line:
                self.assertRegex(line, r"^\s+[A-Z_]+: \$\{\{ inputs\.\w+ \}\}$")

    def test_gh127_ac4_ac6_the_inputs_have_safe_defaults(self) -> None:
        self.assertRegex(self.text, r"publish_type:\n(?:        .*\n)*?        default: after-approval\n")
        self.assertIn("options:\n          - after-approval\n          - staged\n", self.text)
        self.assertRegex(self.text, r"cancel_pending_review:\n(?:        .*\n)*?        type: boolean\n        default: false\n")


if __name__ == "__main__":
    unittest.main()
