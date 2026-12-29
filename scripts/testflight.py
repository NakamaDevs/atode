"""TestFlight helpers for the mobile release (#21, docs/specs/gh-21-testflight.md).

  testflight.py build-number              GITHUB_RUN_NUMBER * 100 + GITHUB_RUN_ATTEMPT
  testflight.py export-options --team T [--destination export|upload]
                                          the ExportOptions.plist for xcodebuild
  testflight.py status --app-id A --version V --build B
                                          wait for the build in App Store Connect

`status` reads the key from ASC_KEY_PATH, ASC_KEY_ID, and ASC_ISSUER_ID. It
signs a token with openssl, so it needs no Python package. It never prints
the key, the token, or the key and issuer IDs.
"""

from __future__ import annotations

import argparse
import base64
import json
import os
import plistlib
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

API = "https://api.appstoreconnect.apple.com"
TOKEN_SECONDS = 1200


def build_number(run_number: str, run_attempt: str) -> int:
    """GH21-AC4: a larger number for each run and each re-run."""
    if not run_number.isdigit() or not run_attempt.isdigit():
        raise ValueError("the run number and the run attempt must be whole numbers")
    run, attempt = int(run_number), int(run_attempt)
    if run < 1 or not 1 <= attempt <= 99:
        raise ValueError("the run number must be 1 or more, and the attempt 1 to 99")
    return run * 100 + attempt


def export_options(team: str, destination: str = "upload") -> bytes:
    """GH21-AC5: for internal TestFlight testing only. `export` writes the same
    app to a local file, for the check before the upload (GH21-AC20)."""
    return plistlib.dumps(
        {
            "method": "app-store-connect",
            "destination": destination,
            "testFlightInternalTestingOnly": True,
            "teamID": team,
            "signingStyle": "automatic",
            "manageAppVersionAndBuildNumber": False,
            "uploadSymbols": True,
        }
    )


def b64url(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).decode().rstrip("=")


def _der_int(data: bytes, at: int) -> tuple[int, int]:
    if data[at] != 0x02:
        raise ValueError("not a DER integer")
    length = data[at + 1]
    start = at + 2
    return int.from_bytes(data[start:start + length], "big"), start + length


def der_to_raw(der: bytes) -> bytes:
    """An ECDSA DER signature to the 64-byte r || s form of JWS ES256."""
    if der[0] != 0x30:
        raise ValueError("not a DER sequence")
    at = 3 if der[1] & 0x80 else 2
    r, at = _der_int(der, at)
    s, _ = _der_int(der, at)
    return r.to_bytes(32, "big") + s.to_bytes(32, "big")


def raw_to_der(raw: bytes) -> bytes:
    """The 64-byte r || s form to an ECDSA DER signature."""
    if len(raw) != 64:
        raise ValueError("an ES256 signature has 64 bytes")
    parts = b""
    for half in (raw[:32], raw[32:]):
        value = half.lstrip(b"\x00") or b"\x00"
        if value[0] & 0x80:
            value = b"\x00" + value
        parts += bytes([0x02, len(value)]) + value
    return bytes([0x30, len(parts)]) + parts


def make_token(key_path: Path, key_id: str, issuer: str, now: int | None = None) -> str:
    """GH21-AC7: an App Store Connect API token, signed with ES256."""
    issued = int(time.time()) if now is None else now
    header = {"alg": "ES256", "kid": key_id, "typ": "JWT"}
    claims = {"iss": issuer, "iat": issued, "exp": issued + TOKEN_SECONDS, "aud": "appstoreconnect-v1"}
    signing_input = f"{b64url(json.dumps(header).encode())}.{b64url(json.dumps(claims).encode())}"
    result = subprocess.run(
        ["openssl", "dgst", "-sha256", "-sign", str(key_path)],
        input=signing_input.encode(), capture_output=True, check=False,
    )
    if result.returncode != 0:
        raise RuntimeError("openssl could not sign the token with the API key")
    return f"{signing_input}.{b64url(der_to_raw(result.stdout))}"


class Api:
    def __init__(self, key_path: Path, key_id: str, issuer: str) -> None:
        self.key_path, self.key_id, self.issuer = key_path, key_id, issuer
        self.token, self.made = "", 0.0

    def get(self, path: str, query: dict[str, str] | None = None) -> dict:
        if time.time() - self.made > TOKEN_SECONDS / 2:
            self.token, self.made = make_token(self.key_path, self.key_id, self.issuer), time.time()
        url = API + path + ("?" + urllib.parse.urlencode(query) if query else "")
        request = urllib.request.Request(url, headers={"Authorization": f"Bearer {self.token}"})
        with urllib.request.urlopen(request, timeout=60) as response:
            return json.load(response)


def status(api: Api, app_id: str, version: str, build: str, timeout: int, interval: int) -> int:
    """GH21-AC6: wait until App Store Connect has processed the build."""
    deadline = time.monotonic() + timeout
    build_id, state = "", ""
    while True:
        try:
            found = api.get(
                "/v1/builds",
                {"filter[app]": app_id, "filter[version]": build,
                 "filter[preReleaseVersion.version]": version, "limit": "1"},
            )["data"]
        except urllib.error.HTTPError as error:
            print(f"App Store Connect answered HTTP {error.code} for the build list.", flush=True)
            found = []
        except urllib.error.URLError as error:
            print(f"App Store Connect could not be reached: {error.reason}", flush=True)
            found = []
        if found:
            build_id = found[0]["id"]
            attributes = found[0]["attributes"]
            state = attributes.get("processingState", "")
            print(f"build {version} ({build}): processingState={state}", flush=True)
            if state in ("FAILED", "INVALID"):
                return 1
            if state == "VALID":
                break
        else:
            print(f"build {version} ({build}): not in App Store Connect yet", flush=True)
        if time.monotonic() > deadline:
            print(f"::error::App Store Connect did not finish build {build} in {timeout} s.", flush=True)
            return 1
        time.sleep(interval)

    print(f"usesNonExemptEncryption={attributes.get('usesNonExemptEncryption')}", flush=True)
    internal = ""
    for _ in range(20):
        try:
            detail = api.get(f"/v1/builds/{build_id}/buildBetaDetail")["data"]["attributes"]
        except urllib.error.URLError as error:
            print(f"buildBetaDetail: {getattr(error, 'code', error.reason)}", flush=True)
            break
        internal = detail.get("internalBuildState", "")
        if internal != "PROCESSING":
            break
        time.sleep(interval)
    print(f"internalBuildState={internal or 'unknown'}", flush=True)
    try:
        groups = api.get("/v1/betaGroups", {"filter[app]": app_id, "filter[builds]": build_id})["data"]
        names = sorted(group["attributes"]["name"] for group in groups)
        print(f"betaGroups={', '.join(names) or '(none)'}", flush=True)
    except urllib.error.URLError as error:
        print(f"betaGroups: {getattr(error, 'code', error.reason)}", flush=True)
    if internal == "MISSING_EXPORT_COMPLIANCE":
        print("::warning::The build waits for the export compliance answer in App Store Connect.", flush=True)
    return 0


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("build-number")
    options = commands.add_parser("export-options")
    options.add_argument("--team", required=True)
    options.add_argument("--destination", choices=("export", "upload"), default="upload")
    check = commands.add_parser("status")
    check.add_argument("--app-id", required=True)
    check.add_argument("--version", required=True)
    check.add_argument("--build", required=True)
    check.add_argument("--timeout", type=int, default=2700)
    check.add_argument("--interval", type=int, default=30)
    args = parser.parse_args(argv)

    if args.command == "build-number":
        try:
            print(build_number(os.environ.get("GITHUB_RUN_NUMBER", ""), os.environ.get("GITHUB_RUN_ATTEMPT", "")))
        except ValueError as error:
            print(f"testflight.py: {error}", file=sys.stderr)
            return 2
        return 0
    if args.command == "export-options":
        sys.stdout.buffer.write(export_options(args.team, args.destination))
        return 0
    missing = [name for name in ("ASC_KEY_PATH", "ASC_KEY_ID", "ASC_ISSUER_ID") if not os.environ.get(name)]
    if missing:
        print(f"testflight.py: set {', '.join(missing)}", file=sys.stderr)
        return 2
    api = Api(Path(os.environ["ASC_KEY_PATH"]), os.environ["ASC_KEY_ID"], os.environ["ASC_ISSUER_ID"])
    return status(api, args.app_id, args.version, args.build, args.timeout, args.interval)


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
