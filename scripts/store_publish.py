"""Publish a chrome-extension release to the Chrome Web Store (GH-127).

    python scripts/store_publish.py check --tag T --ref REF --dir DIR
        Checks the Store ZIP and SHA256SUMS in DIR against the release tag.
        It sends no request.
    python scripts/store_publish.py publish --tag T --ref REF --dir DIR \
            [--publish-type after-approval|staged] [--cancel-pending-review true|false]
        The same checks, then the upload and the submission for review.

.github/workflows/store-publish.yml runs both. The API calls, the sign-in,
and the owner's setup are in docs/specs/gh-127-store-publish.md.

The script uses only the standard library and `git`. It never prints a token
or a value of its environment.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request
import zipfile
from collections.abc import Callable, Mapping
from pathlib import Path

import extension_build as eb
import extension_store as es

ROOT = eb.ROOT
ITEM_ID = "demonegdocanclehldpdkjjfacaddibe"
TAG = re.compile(r"chrome-extension-v([0-9]+\.[0-9]+\.[0-9]+)")
MANIFEST_FILE = "apps/chrome_extension/web/manifest.json"
REASONS_FILE = "apps/chrome_extension/store/permissions.json"

STORE = "https://chromewebstore.googleapis.com"
STORE_SCOPE = "https://www.googleapis.com/auth/chromewebstore"
IAM_SCOPE = "https://www.googleapis.com/auth/iam"
PUBLISH_TYPES = {"after-approval": "DEFAULT_PUBLISH", "staged": "STAGED_PUBLISH"}
# The Store has these states after a good submission.
GOOD_STATES = {"PENDING_REVIEW", "STAGED", "PUBLISHED", "PUBLISHED_TO_TESTERS"}
# A new upload can follow these states.
FREE_STATES = {"REJECTED", "CANCELLED", "PUBLISHED", "PUBLISHED_TO_TESTERS"}
# The API reference uses both names.
UPLOADING = {"IN_PROGRESS", "UPLOAD_IN_PROGRESS"}
POLL_SECONDS = 10

SETTINGS = {
    "CHROME_WEB_STORE_PUBLISHER_ID": re.compile(r"[A-Za-z0-9_-]+"),
    "CHROME_WEB_STORE_WIF_PROVIDER": re.compile(
        r"projects/[0-9]+/locations/global/workloadIdentityPools/[a-z0-9-]+/providers/[a-z0-9-]+"
    ),
    "CHROME_WEB_STORE_SERVICE_ACCOUNT": re.compile(r"[a-z0-9-]+@[a-z0-9.-]+\.gserviceaccount\.com"),
    # GitHub sets these two when the job has `id-token: write`.
    "ACTIONS_ID_TOKEN_REQUEST_URL": re.compile(r"https://\S+"),
    "ACTIONS_ID_TOKEN_REQUEST_TOKEN": re.compile(r"\S+"),
}

# method, URL, headers, body -> status, body
Send = Callable[[str, str, dict[str, str], bytes | None], tuple[int, bytes]]


class StoreError(Exception):
    """The run cannot go on."""


# --- the checks before a Store call ---------------------------------------


def _git(root: Path, *args: str) -> subprocess.CompletedProcess[str]:
    """Run git in [root]. A hook sets GIT_* variables that select another repository, so drop them."""
    environment = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
    return subprocess.run(
        ["git", *args], cwd=root, env=environment, check=False, capture_output=True, text=True, encoding="utf-8"
    )


def _sum_errors(sums: Path, archive: Path) -> list[str]:
    """SHA256SUMS lists the GitHub ZIP too, so check only the line of [archive]."""
    digests = []
    for line in sums.read_text(encoding="utf-8").splitlines():
        digest, _, name = line.partition("  ")
        if name == archive.name:
            digests.append(digest)
    if len(digests) != 1:
        return [f"{sums.name} must have exactly one line for {archive.name}, not {len(digests)}."]
    if hashlib.sha256(archive.read_bytes()).hexdigest() != digests[0]:
        return [f"{archive.name} does not match its SHA-256 in {sums.name}."]
    return []


def check_release(root: Path, folder: Path, tag: str, ref: str) -> list[str]:
    """The problems of the release [tag], with its files in [folder]; empty means good."""
    if ref != "refs/heads/main":
        return [f"The workflow runs only on main, not on {ref!r}."]
    match = TAG.fullmatch(tag)
    if not match:
        return [f"{tag!r} is not a chrome-extension-v<MAJOR.MINOR.PATCH> tag."]
    version = match.group(1)
    commit = _git(root, "rev-parse", "--verify", "--quiet", f"refs/tags/{tag}^{{commit}}").stdout.strip()
    if not commit:
        return [f"The tag {tag} does not exist."]
    if _git(root, "merge-base", "--is-ancestor", commit, "HEAD").returncode != 0:
        return [f"The tag {tag} is not in the history of main."]
    at_tag = {}
    for name in (f"evidence/{tag}/NOTES.md", MANIFEST_FILE, REASONS_FILE):
        shown = _git(root, "show", f"{commit}:{name}")
        if shown.returncode != 0:
            return [f"The tag {tag} has no {name}."]
        at_tag[name] = shown.stdout

    archive, sums = folder / es.store_zip_name(version), folder / "SHA256SUMS"
    missing = [f"{file.name} is not in the release download." for file in (archive, sums) if not file.is_file()]
    if missing:
        return missing
    errors = _sum_errors(sums, archive) or es.verify_zip(archive, version, json.loads(at_tag[REASONS_FILE]))
    if errors:
        return errors
    with zipfile.ZipFile(archive) as zipped, tempfile.TemporaryDirectory() as build:
        manifest = json.loads(zipped.read("manifest.json"))
        if manifest != es.store_manifest(json.loads(at_tag[MANIFEST_FILE])):
            errors.append(f"The manifest differs from {MANIFEST_FILE} at {tag} in more than the key.")
        # verify_zip refused every name that leaves the root.
        zipped.extractall(build)
        for permission in eb.hidden_permissions(Path(build), manifest["permissions"]):
            errors.append(f"No script has a static chrome.{permission} call (GH123-AC2).")
    return errors


# --- HTTP -----------------------------------------------------------------


class _NoRedirect(urllib.request.HTTPRedirectHandler):
    """A redirect could send the Authorization header to another host."""

    def redirect_request(self, *args: object, **kwargs: object) -> None:
        return None


_OPENER = urllib.request.build_opener(_NoRedirect)


def send(method: str, url: str, headers: dict[str, str], body: bytes | None) -> tuple[int, bytes]:
    request = urllib.request.Request(url, data=body, headers=headers, method=method)
    try:
        with _OPENER.open(request, timeout=300) as response:
            return response.status, response.read()
    except urllib.error.HTTPError as error:
        with error:
            return error.code, error.read()
    except OSError as error:
        raise StoreError(
            f"The connection to {urllib.parse.urlsplit(url).hostname} failed ({type(error).__name__}). "
            "The result of the call is not known. Look at the dashboard before you start another run."
        ) from error


def _line(text: object) -> str:
    """Text of a server on one line, so it cannot start a workflow command."""
    return " ".join(str(text).split())[:500]


def call(
    http: Send, what: str, method: str, url: str, token: str | None = None,
    body: bytes | None = None, content_type: str = "application/json",
) -> dict:
    headers = {"Accept": "application/json"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    if body is not None:
        headers["Content-Type"] = content_type
    status, data = http(method, url, headers, body)
    try:
        answer = json.loads(data) if data.strip() else {}
    except ValueError:
        answer = None
    if status != 200:
        # Google APIs give error.message. The token service gives error_description.
        error = answer.get("error") if isinstance(answer, dict) else None
        reason = error.get("message") if isinstance(error, dict) else None
        if isinstance(error, str):
            reason = answer.get("error_description") or error
        raise StoreError(f"{what} failed: HTTP {status}. {_line(reason or 'The answer has no reason.')}")
    if not isinstance(answer, dict):
        raise StoreError(f"{what} failed: the answer is not a JSON object.")
    return answer


# --- sign-in --------------------------------------------------------------


def settings(environment: Mapping[str, str]) -> dict[str, str]:
    values = {name: environment.get(name, "") for name in SETTINGS}
    bad = [name for name, form in SETTINGS.items() if not form.fullmatch(values[name])]
    if bad:
        raise StoreError(f"These values are missing or have a wrong form: {', '.join(bad)}. See the spec of GH-127.")
    return values


def _token(answer: dict, key: str, what: str) -> str:
    value = answer.get(key)
    if not isinstance(value, str) or not value:
        raise StoreError(f"{what} gave no token.")
    return value


def access_token(http: Send, environment: Mapping[str, str]) -> str:
    """A Google access token for the Store, from the OIDC token of the job."""
    values = settings(environment)
    provider = f"//iam.googleapis.com/{values['CHROME_WEB_STORE_WIF_PROVIDER']}"
    audience = urllib.parse.quote(f"https:{provider}", safe="")
    github = call(
        http, "The GitHub sign-in", "GET", f"{values['ACTIONS_ID_TOKEN_REQUEST_URL']}&audience={audience}",
        values["ACTIONS_ID_TOKEN_REQUEST_TOKEN"],
    )
    exchange = {
        "grantType": "urn:ietf:params:oauth:grant-type:token-exchange",
        "audience": provider,
        "scope": IAM_SCOPE,
        "requestedTokenType": "urn:ietf:params:oauth:token-type:access_token",
        "subjectToken": _token(github, "value", "GitHub"),
        "subjectTokenType": "urn:ietf:params:oauth:token-type:jwt",
    }
    federated = call(
        http, "The Google token exchange", "POST", "https://sts.googleapis.com/v1/token",
        body=json.dumps(exchange).encode(),
    )
    account = call(
        http, "The service account sign-in", "POST",
        "https://iamcredentials.googleapis.com/v1/projects/-/serviceAccounts/"
        f"{values['CHROME_WEB_STORE_SERVICE_ACCOUNT']}:generateAccessToken",
        _token(federated, "access_token", "The Google token exchange"),
        json.dumps({"scope": [STORE_SCOPE], "lifetime": "1800s"}).encode(),
    )
    return _token(account, "accessToken", "The service account sign-in")


# --- the Store ------------------------------------------------------------


class StoreClient:
    """The calls of the Chrome Web Store API v2 that a publish needs."""

    def __init__(self, http: Send, token: str, publisher: str) -> None:
        self._http = http
        self._token = token
        self._name = f"publishers/{publisher}/items/{ITEM_ID}"

    def fetch_status(self) -> dict:
        return call(self._http, "fetchStatus", "GET", f"{STORE}/v2/{self._name}:fetchStatus", self._token)

    def cancel_submission(self) -> None:
        call(self._http, "cancelSubmission", "POST", f"{STORE}/v2/{self._name}:cancelSubmission", self._token, b"")

    def upload(self, package: bytes) -> dict:
        url = f"{STORE}/upload/v2/{self._name}:upload"
        return call(self._http, "upload", "POST", url, self._token, package, "application/zip")

    def publish(self, publish_type: str) -> dict:
        body = json.dumps({"publishType": publish_type, "skipReview": False}).encode()
        return call(self._http, "publish", "POST", f"{STORE}/v2/{self._name}:publish", self._token, body)


def _revision(status: dict, which: str) -> tuple[str | None, list[str]]:
    """The state and the versions of the `published` or `submitted` revision."""
    revision = status.get(f"{which}ItemRevisionStatus")
    if not revision:
        return None, []
    versions = [str(c.get("crxVersion", "")) for c in revision.get("distributionChannels", [])]
    return _line(revision.get("state", "ITEM_STATE_UNSPECIFIED")), [_line(v) for v in versions if v]


def _report(status: dict) -> None:
    for which in ("published", "submitted"):
        state, versions = _revision(status, which)
        print(f"Store, {which} version: {', '.join(versions) or 'none'} ({state or 'no state'})")


def _key(version: str) -> tuple[int, ...]:
    return tuple(int(part) for part in version.split(".") if part.isdigit())


def _check_item(status: dict, version: str) -> None:
    """Stop when the item cannot take [version]. A pending review is not checked here."""
    if status.get("takenDown"):
        raise StoreError("The item is taken down. Read the reason in the dashboard first.")
    _, published = _revision(status, "published")
    for other in published:
        if _key(other) >= _key(version):
            raise StoreError(f"Version {other} is published. {version} must be larger.")
    state, versions = _revision(status, "submitted")
    if state == "PENDING_REVIEW" and version in versions:
        raise StoreError(f"Version {version} is already in review.")
    if state is not None and state != "PENDING_REVIEW" and state not in FREE_STATES:
        raise StoreError(
            f"The submission of version {', '.join(versions) or 'unknown'} has the state {state}. "
            "Publish it or discard it in the dashboard first."
        )


def _cancel_review(client: StoreClient, sleep: Callable[[float], None]) -> dict:
    client.cancel_submission()
    for _ in range(30):
        status = client.fetch_status()
        if _revision(status, "submitted")[0] != "PENDING_REVIEW":
            print("The old submission is cancelled.")
            return status
        sleep(POLL_SECONDS)
    raise StoreError("The old submission is still in review after the cancel call. Nothing was uploaded.")


def _upload(client: StoreClient, version: str, package: bytes, sleep: Callable[[float], None]) -> None:
    answer = client.upload(package)
    state = answer.get("uploadState")
    print(f"Upload state: {_line(state)}")
    found = answer.get("crxVersion")
    for _ in range(60):
        if state not in UPLOADING:
            break
        sleep(POLL_SECONDS)
        state = client.fetch_status().get("lastAsyncUploadState")
        print(f"Upload state: {_line(state)}")
    if state in UPLOADING:
        raise StoreError("The upload did not finish in 10 minutes. Nothing was submitted.")
    if state != "SUCCEEDED":
        raise StoreError(f"The upload has the state {_line(state)}. Nothing was submitted.")
    if found and found != version:
        raise StoreError(f"The Store read version {_line(found)}, not {version}. Nothing was submitted.")


def publish(
    client: StoreClient, version: str, package: bytes, publish_type: str, cancel: bool,
    sleep: Callable[[float], None] = time.sleep,
) -> None:
    """Upload [package] and submit it for review (GH127-AC3, AC4, AC6)."""
    status = client.fetch_status()
    _report(status)
    if status.get("warned"):
        print("::warning::The item has a policy warning. Read it in the dashboard.")
    _check_item(status, version)
    state, versions = _revision(status, "submitted")
    if state == "PENDING_REVIEW":
        if not cancel:
            raise StoreError(
                f"Version {', '.join(versions) or 'unknown'} is in review. Nothing was changed. Wait for the result, "
                "or start the workflow with cancel_pending_review. A new submission starts a new review."
            )
        # The review can end before the cancel call, so check the item again.
        _check_item(_cancel_review(client, sleep), version)

    _upload(client, version, package, sleep)
    answer = client.publish(publish_type)
    state = _line(answer.get("state", "ITEM_STATE_UNSPECIFIED"))
    print(f"Submission state: {state} ({publish_type})")
    for warning in (answer.get("warningInfo") or {}).get("warnings", []):
        print(f"::warning::{_line(warning.get('reason'))}: {_line(warning.get('description'))}")
    if state not in GOOD_STATES:
        raise StoreError(f"The submission has the state {state}. Look at the dashboard.")

    for attempt in range(12):
        if attempt:
            sleep(POLL_SECONDS)
        status = client.fetch_status()
        for which in ("submitted", "published"):
            state, versions = _revision(status, which)
            if version in versions:
                _report(status)
                if state not in GOOD_STATES:
                    raise StoreError(f"Version {version} has the state {state}. Look at the dashboard.")
                return
    _report(status)
    raise StoreError(f"The Store accepted the submission but does not show version {version}. Look at the dashboard.")


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description="Publish a chrome-extension release to the Chrome Web Store.")
    commands = parser.add_subparsers(dest="command", required=True)
    for name in ("check", "publish"):
        command = commands.add_parser(name)
        command.add_argument("--tag", required=True)
        command.add_argument("--ref", required=True)
        command.add_argument("--dir", required=True, type=Path)
        if name == "publish":
            command.add_argument("--publish-type", choices=PUBLISH_TYPES, default="after-approval")
            command.add_argument("--cancel-pending-review", choices=("true", "false"), default="false")
    options = parser.parse_args(argv)

    errors = check_release(ROOT, options.dir, options.tag, options.ref)
    if errors:
        for error in errors:
            print(f"::error::{_line(error)}", file=sys.stderr)
        return 1
    print(f"{options.tag}: every check of the Store ZIP passed.", flush=True)
    if options.command == "check":
        return 0

    version = options.tag.removeprefix("chrome-extension-v")
    try:
        token = access_token(send, os.environ)
        client = StoreClient(send, token, os.environ["CHROME_WEB_STORE_PUBLISHER_ID"])
        package = (options.dir / es.store_zip_name(version)).read_bytes()
        publish(client, version, package, PUBLISH_TYPES[options.publish_type], options.cancel_pending_review == "true")
    except StoreError as error:
        print(f"::error::{_line(error)}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
