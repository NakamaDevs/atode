"""Tests for scripts/smoke.sh (M7-AC9, M7-AC10, GH-64). Run with `mise run scripts:test`.

The script runs with fake `curl` and `ssh`. The fake curl answers like the
Atode server: 401 without the right bearer token, and `save` and `list`
with it, and `update` with a tombstone. It remembers saved urls in a
state file, and a tombstone removes the url from it.
"""

from __future__ import annotations

import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TOKEN = "c" * 64
EXE_KEY = "exe1." + "K" * 26

FAKE_CURL = r"""#!/bin/sh
case $* in *exe1.*) echo "curl argument holds the exe.dev key" >>"$FAKE_LOG" ;; esac
out=/dev/null data= auth=none url= accept=
while [ $# -gt 0 ]; do
  case $1 in
    --output) out=$2; shift ;;
    --dump-header) headers=$2; shift ;;
    --data) data=$2; shift ;;
    --write-out|--max-time) shift ;;
    http*) url=$1 ;;
    --header)
      case $2 in
        @*) h=$(cat "${2#@}") ;;
        *) h=$2 ;;
      esac
      case $h in
        *"Bearer exe1."*) auth=exe ;;
        *"Bearer $FAKE_TOKEN"*) auth=good ;;
        *Bearer*) [ "$auth" = good ] || auth=wrong ;;
        Accept:*) accept=${h#Accept: } ;;
      esac
      shift ;;
  esac
  shift
done
case $url in
  https://exe.dev/exec)
    echo "curl exe.dev auth=$auth data=$data" >>"$FAKE_LOG"
    printf '%s' "${FAKE_EXE_BODY-}" >"$out"
    printf '%s' "${FAKE_EXE_CODE:-200}"; exit 0 ;;
  https://atode-hdd.exe.xyz/auth/github/start)
    echo "curl old sign-in" >>"$FAKE_LOG"
    printf '' >"$out"
    printf '%s' "${FAKE_OLD_SIGNIN:-308 https://atode.nakamadevs.com/auth/github/start}"
    exit 0 ;;
  https://atode-hdd.exe.xyz/link) echo "curl old link" >>"$FAKE_LOG" ;;
esac
case $url in
  https://atode-hdd.exe.xyz:8090/)
    echo "curl admin accept=$accept" >>"$FAKE_LOG"
    printf '' >"$out"
    printf 'HTTP/1.1 %s\r\n%s\r\n' "${FAKE_ADMIN_CODE:-401}" "${FAKE_ADMIN_AUTH-www-authenticate: Basic realm=\"exe.dev\"}" >"$headers"
    printf '%s' "${FAKE_ADMIN_CODE:-401}"
    exit 0 ;;
esac
case $url in
  */fonts/Inter-Regular.ttf)
    echo "curl font" >>"$FAKE_LOG"
    printf 'font' >"$out"
    printf 'HTTP/1.1 200 OK\r\n%s\r\n' "${FAKE_FONT_TYPE-content-type: font/ttf}" >"$headers"
    printf '%s' "${FAKE_FONT_CODE:-200}"
    exit 0 ;;
  */)
    echo "curl web" >>"$FAKE_LOG"
    printf '%s' "${FAKE_WEB_BODY-<title>Atode</title>}" >"$out"
    printf 'HTTP/1.1 200 OK\r\n%s\r\n' "${FAKE_WEB_CSP-content-security-policy: default-src 'none'; script-src 'self'; style-src 'self'; img-src 'self'; font-src 'self'; connect-src 'self'; form-action 'self'; base-uri 'none'; frame-ancestors 'none'}" >"$headers"
    printf '%s' "${FAKE_WEB_CODE:-200}"
    exit 0 ;;
  */auth/github/start)
    echo "curl sign-in" >>"$FAKE_LOG"
    printf '' >"$out"
    printf '%s' "${FAKE_SIGNIN:-302 https://github.com/login/oauth/authorize?client_id=x}"
    exit 0 ;;
esac
case $url in
  */.well-known/oauth-authorization-server)
    echo "curl metadata" >>"$FAKE_LOG"
    printf '%s' "${FAKE_METADATA-{\"issuer\":\"https://atode.nakamadevs.com\",\"token_endpoint\":\"https://atode.nakamadevs.com/oauth/token\"\}}" >"$out"
    printf '%s' "${FAKE_METADATA_CODE:-200}"; exit 0 ;;
  */oauth/authorize\?*)
    echo "curl authorize" >>"$FAKE_LOG"
    printf '' >"$out"; printf '%s' "${FAKE_AUTHORIZE:-400 }"; exit 0 ;;
  */.well-known/oauth-protected-resource/mcp)
    echo "curl mcp metadata" >>"$FAKE_LOG"
    printf '%s' "${FAKE_MCP_METADATA-{\"resource\":\"https://atode.nakamadevs.com/mcp\",\"authorization_servers\":[\"https://atode.nakamadevs.com\"]\}}" >"$out"
    printf '%s' "${FAKE_MCP_METADATA_CODE:-200}"; exit 0 ;;
  */mcp)
    echo "curl mcp auth=$auth" >>"$FAKE_LOG"
    printf '' >"$out"
    printf 'HTTP/1.1 %s\r\n%s\r\n' "${FAKE_MCP_CODE:-401}" "${FAKE_MCP_CHALLENGE-www-authenticate: Bearer resource_metadata=\"https://atode.nakamadevs.com/.well-known/oauth-protected-resource/mcp\", scope=\"links\"}" >"$headers"
    printf '%s' "${FAKE_MCP_CODE:-401}"; exit 0 ;;
  */auth/passkey/sign-in)
    case $(cat "${data#@}") in
      *atode-ios* | *atode-android*) echo "curl passkey app" >>"$FAKE_LOG"
        printf '' >"$out"; printf '%s' "${FAKE_APP_PASSKEY_CODE:-403}"; exit 0 ;;
    esac
    echo "curl passkey" >>"$FAKE_LOG"
    printf '' >"$out"; printf '%s' "${FAKE_PASSKEY_CODE:-403}"; exit 0 ;;
  */auth/passkey/options)
    echo "curl passkey options" >>"$FAKE_LOG"
    printf '%s' "${FAKE_OPTIONS_BODY-{\"challenge\":\"abc\",\"rpId\":\"atode.nakamadevs.com\"\}}" >"$out"
    printf '%s' "${FAKE_OPTIONS_CODE:-200}"; exit 0 ;;
  */.well-known/apple-app-site-association)
    echo "curl apple" >>"$FAKE_LOG"
    apple_body='{"webcredentials":{"apps":["SZP43QR59Q.com.nakamadevs.atode"]},"applinks":{"details":[{"appIDs":["SZP43QR59Q.com.nakamadevs.atode"],"components":[{"/":"/app/oauth/ios"}]}]}}'
    printf '%s' "${FAKE_APPLE_BODY-$apple_body}" >"$out"
    printf '%s' "${FAKE_APPLE_CODE:-200} ${FAKE_APPLE_TYPE-application/json}"; exit 0 ;;
  */.well-known/assetlinks.json)
    echo "curl assetlinks" >>"$FAKE_LOG"
    links_body='[{"relation":["delegate_permission/common.handle_all_urls","delegate_permission/common.get_login_creds"],"target":{"namespace":"android_app","package_name":"com.nakamadevs.atode","sha256_cert_fingerprints":["E4:68:B0:D2:0C:50:92:F5:8D:0F:12:E3:AF:1F:4E:0B:F5:E4:05:C7:DA:62:99:82:ED:4C:19:10:7B:B2:45:46","18:09:68:8F:88:17:91:4C:4B:8F:CA:83:08:47:BD:1C:22:82:81:59:F4:5E:00:1A:B8:BE:4D:C5:48:7F:DB:4E","2C:13:2A:BE:A7:AC:49:C6:D5:1F:B8:99:F2:20:FD:FA:FB:8F:99:D0:C3:D4:15:07:27:F6:F4:E0:4F:0F:23:79"]}}]'
    printf '%s' "${FAKE_LINKS_BODY-$links_body}" >"$out"
    printf '%s' "${FAKE_LINKS_CODE:-200} application/json"; exit 0 ;;
  */app/oauth/android\?*)
    echo "curl android redirect page" >>"$FAKE_LOG"
    printf '%s' "${FAKE_ANDROID_PAGE_BODY-<h1>Go back to the Atode app</h1>}" >"$out"
    printf '%s' "${FAKE_ANDROID_PAGE_CODE:-200}"; exit 0 ;;
  */app/oauth/ios\?*)
    echo "curl app redirect page" >>"$FAKE_LOG"
    printf '%s' "${FAKE_APP_PAGE_BODY-<h1>Go back to the Atode app</h1>}" >"$out"
    printf '%s' "${FAKE_APP_PAGE_CODE:-200}"; exit 0 ;;
  */auth/email/status)
    echo "curl email status" >>"$FAKE_LOG"
    printf '' >"$out"; printf '%s' "${FAKE_EMAIL_STATUS_CODE:-401}"; exit 0 ;;
  */auth/email/recover)
    echo "curl email recover $data" >>"$FAKE_LOG"
    ok_body='{"ok":true}'
    printf '%s\n' "${FAKE_RECOVER_BODY-$ok_body}" >"$out"
    printf '%s' "${FAKE_RECOVER_CODE:-200}"; exit 0 ;;
esac
case $url in
  */device)
    body=$(cat "${data#@}")
    case $body in
      *'"method":"refresh"'*)
        echo "curl device refresh" >>"$FAKE_LOG"
        if [ -n "${FAKE_KILL_AT_REFRESH:-}" ]; then
          # Stop the smoke script: the parent of this subshell.
          kill -TERM "$(ps -o ppid= -p "$PPID" | tr -d ' ')"
        fi
        printf '' >"$out"; printf '%s' "${FAKE_REFRESH_CODE:-401}"; exit 0 ;;
      *'"method":"start"'*"$FAKE_TOKEN"*)
        echo "curl device start" >>"$FAKE_LOG"
        printf '%s' "${FAKE_START_BODY-{\"__className__\":\"TokenNotTraded\"\}}" >"$out"
        printf '%s' "${FAKE_START_CODE:-400}"; exit 0 ;;
    esac
    printf '' >"$out"; printf '404'; exit 0 ;;
esac
echo "curl auth=$auth" >>"$FAKE_LOG"
if [ "$auth" != good ]; then
  printf '' >"$out"; printf '%s' "${FAKE_NOAUTH_CODE:-401}"; exit 0
fi
case $data in
  *'"method":"save"'*)
    url=$(printf '%s' "$data" | sed 's/.*"url":"\([^"]*\)".*/\1/')
    echo "$url" >>"$FAKE_STATE"
    printf '[{"__className__":"SaveOutcome","link":{"url":"%s"},"created":true}]' "$url" >"$out" ;;
  *'"method":"update"'*)
    if [ -n "${FAKE_UPDATE_CODE:-}" ]; then
      printf '' >"$out"; printf '%s' "$FAKE_UPDATE_CODE"; exit 0
    fi
    states=""
    for u in $(printf '%s' "$data" | grep -o '"url":"[^"]*"' | sed 's/"url":"//; s/"$//'); do
      state=$(printf '%s' "$data" | grep -o "\"url\":\"$u\"[^}]*}[^}]*}")
      case $state in
        *'"deletedAt":"'*) deleted=yes ;;
        *) deleted=no ;;
      esac
      echo "curl update $u deleted=$deleted" >>"$FAKE_LOG"
      if [ "$deleted" = yes ]; then
        grep -vxF "$u" "$FAKE_STATE" >"$FAKE_STATE.new" || true
        mv "$FAKE_STATE.new" "$FAKE_STATE"
        # The order of the fields of a LinkStateData answer of the server.
        states="$states{\"__className__\":\"LinkStateData\",\"link\":{\"__className__\":\"LinkData\",\"url\":\"$u\",\"normalizedUrl\":\"$u\",\"title\":\"Atode smoke check\",\"savedAt\":\"2026-12-14T00:00:00.000Z\",\"tags\":[],\"favorite\":false,\"source\":\"manual\"},\"readChangedAt\":\"2026-12-14T00:00:00.000Z\",\"archivedChangedAt\":\"2026-12-14T00:00:00.000Z\",\"tagsChangedAt\":\"2026-12-14T00:00:00.000Z\",\"favoriteChangedAt\":\"2026-12-14T00:00:00.000Z\",\"deletedAt\":\"2026-12-14T00:00:01.000Z\"},"
      fi
    done
    printf '[%s]' "${states%,}" >"$out" ;;
  *'"method":"search"'*)
    echo "curl search $(printf '%s' "$data" | grep -o '"cursor":"[^"]*"' || echo first)" >>"$FAKE_LOG"
    case $data in
      *'"build":"smoke/'[0-9]*) ;;
      *) echo "curl list with no build" >>"$FAKE_LOG" ;;
    esac
    if [ -n "${FAKE_SEARCH_CODE:-}" ]; then
      printf '' >"$out"; printf '%s' "$FAKE_SEARCH_CODE"; exit 0
    fi
    if [ "${FAKE_SEARCH_ENDLESS:-0}" = 1 ]; then
      # A server whose pages never end, and that never gives the link.
      printf '{"states":[],"cursor":"more"}' >"$out"; printf '200'; exit 0
    fi
    if [ "${FAKE_SEARCH_PAGES:-0}" = 1 ]; then
      case $data in
        *'"cursor":"'*) ;;
        *)
          printf '{"states":[{"link":{"url":"https://other.example/"}}],"cursor":"next"}' >"$out"
          printf '200'; exit 0 ;;
      esac
    fi
    states=""
    if [ "${FAKE_SEARCH_DROPS:-0}" != 1 ]; then
      while IFS= read -r u; do states="$states,{\"link\":{\"url\":\"$u\",\"normalizedUrl\":\"$u\"}}"; done <"$FAKE_STATE"
    fi
    printf '{"__className__":"LinkStatePage","states":[%s]}' "${states#,}" >"$out" ;;
  *'"method":"list"'*)
    echo "curl list $(printf '%s' "$data" | sed 's/.*"cursor":\([^,]*\),.*/cursor=\1/')" >>"$FAKE_LOG"
    case $data in
      *'"build":"smoke/'[0-9]*) ;;
      *) echo "curl list with no build" >>"$FAKE_LOG" ;;
    esac
    # A large account: the first page never has the new link.
    printf '{"links":[{"url":"https://other.example/"}],"cursor":"1","hasMore":true}' >"$out" ;;
esac
printf '200'
"""

FAKE_SSH = r"""#!/bin/sh
echo "ssh $*" >>"$FAKE_LOG"
case $* in
  *atode/shared/api-token*) echo "$FAKE_TOKEN" ;;
  "exe.dev share show atode-hdd")
    if [ -n "${FAKE_SHARE_FAILS:-}" ]; then exit 255; fi
    printf '%s\n' "${FAKE_SHARE-$SHARE_DEFAULT}" ;;
esac
exit 0
"""

# The Keychain command of macOS. Without FAKE_EXE_KEY it finds no item (44).
FAKE_SECURITY = r"""#!/bin/sh
echo "security $*" >>"$FAKE_LOG"
[ -n "${FAKE_EXE_KEY:-}" ] || exit 44
printf '%s\n' "$FAKE_EXE_KEY"
"""

# The answer of https://exe.dev/exec to `share show atode-hdd`, 2026-12-16.
SHARE_JSON = (
    '{"vm_name":"atode-hdd","status":"public","port":8080,'
    '"url":"https://atode-hdd.exe.xyz","users":[],"links":[],"teams":[],'
    '"team_access":false,"team_ssh":false,"team_shelley":false}'
)

# The format that `ssh exe.dev share show atode-hdd` printed for server-v0.5.0.
SHARE_ONE_PORT = """
Sharing for VM 'atode-hdd'
URL: https://atode-hdd.exe.xyz/
Port: 8080
Mode: PUBLIC - Anyone can access this VM without authentication

Note: This VM is publicly accessible. Individual shares are not needed.
To make it private, use: share set-private atode-hdd
"""


class SmokeTest(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.bin = self.tmp / "bin"
        self.bin.mkdir()
        for name, body in (("curl", FAKE_CURL), ("ssh", FAKE_SSH), ("security", FAKE_SECURITY)):
            (self.bin / name).write_text(body, encoding="utf-8")
            (self.bin / name).chmod(0o755)
        self.evidence = self.tmp / "evidence"
        self.evidence.mkdir()
        self.log = self.tmp / "calls.log"
        self.state = self.tmp / "state"
        self.log.touch()
        self.state.touch()

    def smoke(self, **env: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            ["sh", str(ROOT / "scripts" / "smoke.sh")],
            cwd=ROOT,
            env={
                "PATH": f"{self.bin}:/usr/bin:/bin",
                "HOME": str(self.tmp),
                "ATODE_EVIDENCE_DIR": str(self.evidence),
                "FAKE_TOKEN": TOKEN,
                "FAKE_LOG": str(self.log),
                "FAKE_STATE": str(self.state),
                "SHARE_DEFAULT": SHARE_ONE_PORT,
                **env,
            },
            capture_output=True, text=True, check=False, timeout=60,
        )

    def test_GH13_AC1_only_port_8080_is_public(self) -> None:
        result = self.smoke()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        output = (self.evidence / "smoke-output.txt").read_text()
        self.assertIn("PASS share show marks only port 8080 public", output)
        self.assertIn("ssh exe.dev share show atode-hdd", self.log.read_text())
        self.assertEqual(
            (self.evidence / "share-show-output.txt").read_text().strip(),
            SHARE_ONE_PORT.strip(),
        )

    def test_GH13_AC2_fails_when_port_8090_is_public(self) -> None:
        share = SHARE_ONE_PORT.replace(
            "\nNote:", "Port: 8090\nMode: PUBLIC - Anyone can access\n\nNote:")
        result = self.smoke(FAKE_SHARE=share)
        self.assertEqual(result.returncode, 1)
        output = (self.evidence / "smoke-output.txt").read_text()
        self.assertIn("FAIL share show marks port 8090 public", output)

    def test_GH13_AC2_fails_when_another_port_is_public(self) -> None:
        result = self.smoke(FAKE_SHARE=SHARE_ONE_PORT.replace("Port: 8080", "Port: 3000"))
        self.assertEqual(result.returncode, 1)
        output = (self.evidence / "smoke-output.txt").read_text()
        self.assertIn("FAIL share show marks port 3000 public", output)
        self.assertIn("FAIL share show does not mark port 8080 public", output)

    def test_GH13_AC2_fails_when_share_show_names_no_port(self) -> None:
        result = self.smoke(FAKE_SHARE="Sharing for VM 'atode-hdd'\nsomething new")
        self.assertEqual(result.returncode, 1)
        output = (self.evidence / "smoke-output.txt").read_text()
        self.assertIn("FAIL share show does not mark port 8080 public", output)

    def test_GH13_AC2_fails_when_share_show_fails(self) -> None:
        result = self.smoke(FAKE_SHARE_FAILS="1")
        self.assertEqual(result.returncode, 1)
        output = (self.evidence / "smoke-output.txt").read_text()
        self.assertIn("FAIL ssh exe.dev share show atode-hdd failed", output)

    def test_GH104_AC1_reads_the_ports_through_the_api(self) -> None:
        result = self.smoke(FAKE_EXE_KEY=EXE_KEY, FAKE_EXE_BODY=SHARE_JSON)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("PASS share show marks only port 8080 public", result.stdout)
        log = self.log.read_text()
        self.assertIn("curl exe.dev auth=exe data=share show atode-hdd", log)
        self.assertNotIn("ssh exe.dev", log)
        self.assertEqual(
            (self.evidence / "share-show-output.txt").read_text().strip(), SHARE_JSON)

    def test_GH104_AC1_fails_when_the_api_names_another_port(self) -> None:
        result = self.smoke(
            FAKE_EXE_KEY=EXE_KEY, FAKE_EXE_BODY=SHARE_JSON.replace("8080", "8090"))
        self.assertEqual(result.returncode, 1)
        self.assertIn("FAIL share show marks port 8090 public", result.stdout)
        self.assertIn("FAIL share show does not mark port 8080 public", result.stdout)

    def test_GH104_AC1_fails_when_the_api_says_private(self) -> None:
        result = self.smoke(
            FAKE_EXE_KEY=EXE_KEY,
            FAKE_EXE_BODY=SHARE_JSON.replace('"public"', '"private"'))
        self.assertEqual(result.returncode, 1)
        self.assertIn("FAIL share show does not mark port 8080 public", result.stdout)

    def test_GH104_AC2_uses_ssh_without_a_key(self) -> None:
        result = self.smoke()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        log = self.log.read_text()
        self.assertIn("security find-generic-password", log)
        self.assertNotIn("curl exe.dev", log)
        self.assertIn("ssh exe.dev share show atode-hdd", log)

    def test_GH104_AC2_uses_ssh_when_the_key_is_refused(self) -> None:
        result = self.smoke(FAKE_EXE_KEY=EXE_KEY, FAKE_EXE_CODE="403")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("INFO the exe.dev API answered 403", result.stdout)
        self.assertIn("ssh exe.dev share show atode-hdd", self.log.read_text())
        self.assertIn("PASS share show marks only port 8080 public", result.stdout)

    def test_GH104_AC3_no_output_or_argument_holds_the_key(self) -> None:
        result = self.smoke(FAKE_EXE_KEY=EXE_KEY, FAKE_EXE_BODY=SHARE_JSON)
        self.assertIn("curl exe.dev auth=exe", self.log.read_text())
        self.assertNotIn("argument holds the exe.dev key", self.log.read_text())
        self.assertNotIn(EXE_KEY, result.stdout + result.stderr)
        for path in self.evidence.iterdir():
            self.assertNotIn(EXE_KEY, path.read_text(), path.name)

    def test_GH13_AC3_the_admin_port_asks_for_the_exe_dev_login(self) -> None:
        result = self.smoke()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        output = (self.evidence / "smoke-output.txt").read_text()
        self.assertIn(
            "PASS the admin port asks for the exe.dev login (401)", output)
        self.assertIn("curl admin accept=*/*", self.log.read_text())

    def test_GH13_AC3_fails_when_the_admin_port_answers(self) -> None:
        result = self.smoke(FAKE_ADMIN_CODE="200", FAKE_ADMIN_AUTH="")
        self.assertEqual(result.returncode, 1)
        output = (self.evidence / "smoke-output.txt").read_text()
        self.assertIn(
            "FAIL the admin port answered 200 without the exe.dev login", output)

    def test_GH13_AC3_fails_without_the_exe_dev_realm(self) -> None:
        result = self.smoke(FAKE_ADMIN_AUTH="www-authenticate: Basic realm=\"other\"")
        self.assertEqual(result.returncode, 1)
        output = (self.evidence / "smoke-output.txt").read_text()
        self.assertIn(
            "FAIL the admin port answered 401 without the exe.dev login", output)

    def test_GH31_AC11_checks_the_old_name_too(self) -> None:
        result = self.smoke()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        output = (self.evidence / "smoke-output.txt").read_text()
        self.assertIn("PASS the old name answers a token call (200)", output)
        self.assertIn("PASS the old name sends sign-in to https://atode.nakamadevs.com (308)", output)
        self.assertIn("curl old link", self.log.read_text())

    def test_GH31_AC11_an_old_name_that_signs_in_itself_fails(self) -> None:
        result = self.smoke(FAKE_OLD_SIGNIN="302 https://github.com/login/oauth/authorize?client_id=x")
        self.assertEqual(result.returncode, 1)
        output = (self.evidence / "smoke-output.txt").read_text()
        self.assertIn("FAIL the old name answered sign-in with 302", output)

    def test_GH31_AC11_an_empty_old_name_skips_its_checks(self) -> None:
        result = self.smoke(ATODE_LEGACY_URL="")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertNotIn("old name", (self.evidence / "smoke-output.txt").read_text())

    def test_M7_AC9_passes_against_a_server_that_checks_the_token(self) -> None:
        result = self.smoke()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        output = (self.evidence / "smoke-output.txt").read_text()
        for line in (
            "PASS list with no token is refused (401)",
            "PASS list with a wrong token is refused (401)",
            "PASS save with the token works (200)",
            "PASS list with the token works (200)",
            "PASS search with the token finds the saved link",
        ):
            self.assertIn(line, output)
        self.assertEqual(result.stdout, output)

    def updates(self) -> list[str]:
        return [line for line in self.log.read_text().splitlines() if line.startswith("curl update ")]

    def test_GH64_AC1_the_smoke_link_gets_a_tombstone(self) -> None:
        result = self.smoke()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        output = (self.evidence / "smoke-output.txt").read_text()
        self.assertIn("PASS the smoke link is deleted with a tombstone (200)", output)
        self.assertIn("PASS search no longer finds the smoke link", output)
        updates = self.updates()
        self.assertEqual(len(updates), 1, updates)
        self.assertRegex(updates[0], r"^curl update https://atode-smoke\.example/\d{8}T\d{6}Z deleted=yes$")
        self.assertNotIn("atode-smoke.example", self.state.read_text())
        log = self.log.read_text()
        self.assertLess(log.index("curl search first"), log.index("curl update "))

    def test_GH64_AC2_a_stopped_run_still_sends_the_tombstone(self) -> None:
        result = self.smoke(FAKE_KILL_AT_REFRESH="1")
        self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
        updates = self.updates()
        self.assertEqual(len(updates), 1, self.log.read_text())
        self.assertIn("deleted=yes", updates[0])
        self.assertNotIn("atode-smoke.example", self.state.read_text())
        self.assertIn("the smoke link is deleted with a tombstone", result.stdout)

    def test_GH64_AC3_links_of_a_killed_run_get_a_tombstone(self) -> None:
        left = "https://atode-smoke.example/20261201T000000Z"
        self.state.write_text(left + "\n")
        result = self.smoke()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        updates = self.updates()
        self.assertEqual(updates[0], f"curl update {left} deleted=yes", updates)
        self.assertEqual(len(updates), 2, updates)
        self.assertIn("INFO 1 smoke link of an earlier run is deleted with a tombstone", result.stdout)
        log = self.log.read_text()
        self.assertLess(log.index(f"curl update {left}"), log.index("curl device refresh"))

    def test_GH64_AC3_no_earlier_link_sends_no_extra_update(self) -> None:
        result = self.smoke()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertNotIn("earlier run", result.stdout)

    def test_GH64_AC4_no_sql_delete(self) -> None:
        result = self.smoke()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertNotIn("psql", self.log.read_text())
        script = (ROOT / "scripts" / "smoke.sh").read_text(encoding="utf-8")
        self.assertNotIn("DELETE FROM", script)
        self.assertNotIn("psql", script)

    def test_GH64_AC5_a_failed_tombstone_fails_the_check(self) -> None:
        result = self.smoke(FAKE_UPDATE_CODE="500")
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertRegex(
            result.stdout,
            r"FAIL the tombstone of https://atode-smoke\.example/\d{8}T\d{6}Z answered 500",
        )

    def test_GH64_AC6_the_documents(self) -> None:
        text = (ROOT / "docs" / "deployment.md").read_text(encoding="utf-8")
        self.assertIn("Migrated client", text)
        self.assertIn("tombstone", text)
        self.assertNotIn("smoke link (`https://atode-smoke.example/<time>`) from the database", text)

    def test_GH53_AC36_the_sign_in_routes_answer(self) -> None:
        result = self.smoke()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        for line in (
            "PASS the sign-in metadata names https://atode.nakamadevs.com as the issuer (200)",
            "PASS authorize with an unknown client is refused with no redirect (400)",
            "PASS a passkey sign-in with a made-up answer is refused (403)",
        ):
            self.assertIn(line, result.stdout)

    def test_GH51_AC25_the_mcp_routes_answer(self) -> None:
        result = self.smoke()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        for line in (
            "PASS the MCP metadata names https://atode.nakamadevs.com/mcp as the resource (200)",
            "PASS the MCP endpoint with no token is refused and names its metadata (401)",
        ):
            self.assertIn(line, result.stdout)
        self.assertIn("curl mcp auth=none", self.log.read_text(encoding="utf-8"))

    def test_GH51_AC25_fails_when_the_metadata_names_another_resource(self) -> None:
        result = self.smoke(
            FAKE_MCP_METADATA='{"resource":"https://other.example/mcp","authorization_servers":["https://atode.nakamadevs.com"]}'
        )
        self.assertEqual(result.returncode, 1)
        self.assertIn("FAIL the MCP metadata answered 200, or names another resource", result.stdout)

    def test_GH51_AC25_fails_when_the_endpoint_answers_with_no_token(self) -> None:
        result = self.smoke(FAKE_MCP_CODE="200")
        self.assertEqual(result.returncode, 1)
        self.assertIn("FAIL the MCP endpoint with no token answered 200", result.stdout)

    def test_GH51_AC25_fails_when_the_refusal_names_no_metadata(self) -> None:
        result = self.smoke(FAKE_MCP_CHALLENGE="www-authenticate: Bearer")
        self.assertEqual(result.returncode, 1)
        self.assertIn("FAIL the MCP endpoint with no token answered 401", result.stdout)

    def test_GH51_AC25_a_rate_limited_run_does_not_fail_the_mcp_checks(self) -> None:
        result = self.smoke(FAKE_MCP_METADATA_CODE="429", FAKE_MCP_CODE="429", FAKE_MCP_CHALLENGE="")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        for line in (
            "PASS the MCP metadata is rate limited, so it is not checked (429)",
            "PASS the MCP endpoint is rate limited, so the refusal is not checked (429)",
        ):
            self.assertIn(line, result.stdout)

    def test_GH53_AC36_fails_when_the_metadata_names_another_issuer(self) -> None:
        result = self.smoke(FAKE_METADATA='{"issuer":"https://other.example","token_endpoint":"https://other.example/oauth/token"}')
        self.assertEqual(result.returncode, 1)
        self.assertIn("FAIL the sign-in metadata answered 200, or names another issuer", result.stdout)

    def test_GH53_AC36_fails_when_authorize_redirects_an_unknown_client(self) -> None:
        result = self.smoke(FAKE_AUTHORIZE="302 http://127.0.0.1:9/callback?error=x")
        self.assertEqual(result.returncode, 1)
        self.assertIn("FAIL authorize with an unknown client answered 302", result.stdout)

    def test_GH53_AC36_a_rate_limited_run_does_not_fail_the_sign_in_checks(self) -> None:
        result = self.smoke(FAKE_METADATA_CODE="429", FAKE_AUTHORIZE="429 ", FAKE_PASSKEY_CODE="429")
        for line in (
            "PASS the sign-in metadata is rate limited, so it is not checked (429)",
            "PASS authorize is rate limited, so the refusal is not checked (429)",
            "PASS a passkey sign-in with a made-up answer is refused (429)",
        ):
            self.assertIn(line, result.stdout)

    def test_GH53_AC36_fails_when_a_made_up_passkey_answer_signs_in(self) -> None:
        result = self.smoke(FAKE_PASSKEY_CODE="200")
        self.assertEqual(result.returncode, 1)
        self.assertIn("FAIL a passkey sign-in with a made-up answer is refused (200)", result.stdout)

    def test_GH55_AC22_the_recovery_email_routes_answer(self) -> None:
        result = self.smoke()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        for line in (
            "PASS the recovery email of an account needs a session (401)",
            "PASS a recovery request gets the one answer for every address (200)",
        ):
            self.assertIn(line, result.stdout)
        # The address of the check is in a reserved domain.
        self.assertIn('curl email recover {"email":"atode-smoke@example.invalid"}', self.log.read_text())

    def test_GH55_AC22_email_off_and_a_rate_limit_do_not_fail(self) -> None:
        result = self.smoke(FAKE_RECOVER_CODE="503", FAKE_RECOVER_BODY='{"error":"email_off"}')
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("PASS recovery email is off: the owner did not write shared/email.env (503)", result.stdout)
        result = self.smoke(FAKE_RECOVER_CODE="429", FAKE_RECOVER_BODY="", FAKE_EMAIL_STATUS_CODE="429")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("PASS a recovery request is rate limited, so it is not checked (429)", result.stdout)

    def test_GH55_AC22_fails_on_another_answer(self) -> None:
        result = self.smoke(FAKE_RECOVER_BODY='{"ok":true,"account":true}')
        self.assertEqual(result.returncode, 1)
        self.assertIn("FAIL a recovery request answered 200", result.stdout)
        result = self.smoke(FAKE_EMAIL_STATUS_CODE="200")
        self.assertEqual(result.returncode, 1)
        self.assertIn("FAIL the recovery email of an account needs a session (200)", result.stdout)

    def test_M8_AC20_an_unknown_atode_token_is_refused(self) -> None:
        result = self.smoke()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("PASS list with an unknown atode_ token is refused (401)", result.stdout)

    def test_M9_AC24_a_rate_limited_refusal_still_passes(self) -> None:
        # Six smoke runs in 10 minutes reach the M9 failure limit. Then the
        # refusals are 429, which still refuse the call.
        result = self.smoke(FAKE_NOAUTH_CODE="429")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        for line in (
            "PASS list with no token is refused (429)",
            "PASS list with a wrong token is refused (429)",
            "PASS list with an unknown atode_ token is refused (429)",
        ):
            self.assertIn(line, result.stdout)

    def test_M8_AC20_fails_when_an_unknown_atode_token_works(self) -> None:
        result = self.smoke(FAKE_NOAUTH_CODE="200")
        self.assertIn("FAIL list with an unknown atode_ token", result.stdout)

    def test_GH54_an_unknown_refresh_token_is_refused(self) -> None:
        result = self.smoke()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn(
            "PASS device.refresh with an unknown refresh token is refused (401)",
            result.stdout,
        )

    def test_GH54_fails_when_the_server_has_no_device_endpoint(self) -> None:
        result = self.smoke(FAKE_REFRESH_CODE="404")
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("FAIL device.refresh with an unknown refresh token", result.stdout)

    def test_GH54_the_token_of_the_check_is_not_traded(self) -> None:
        result = self.smoke()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn(
            "PASS device.start does not trade the token of this check (400)",
            result.stdout,
        )

    def test_GH54_fails_when_the_server_trades_the_token_of_the_check(self) -> None:
        result = self.smoke(FAKE_START_CODE="200", FAKE_START_BODY="{}")
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("FAIL device.start answered 200", result.stdout)

    def test_GH54_a_rate_limited_start_passes_and_says_so(self) -> None:
        result = self.smoke(FAKE_START_CODE="429", FAKE_START_BODY="")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("PASS device.start is rate limited", result.stdout)

    def test_GH54_the_token_is_in_no_argument_of_curl(self) -> None:
        (self.bin / "curl").write_text(
            FAKE_CURL.replace("#!/bin/sh\n", '#!/bin/sh\necho "argv $*" >>"$FAKE_LOG"\n', 1),
            encoding="utf-8",
        )
        result = self.smoke()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertNotIn(TOKEN, self.log.read_text())

    def test_M8_AC20_sign_in_redirects_to_github(self) -> None:
        result = self.smoke()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("PASS sign-in redirects to GitHub (302)", result.stdout)

    def test_M8_AC20_sign_in_before_the_oauth_app_exists(self) -> None:
        result = self.smoke(FAKE_SIGNIN="503 ")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("PASS sign-in is not configured yet (503)", result.stdout)

    def test_M8_AC20_fails_when_sign_in_goes_elsewhere(self) -> None:
        for answer in ("302 https://evil.example/", "200 ", "500 "):
            result = self.smoke(FAKE_SIGNIN=answer)
            self.assertNotEqual(result.returncode, 0, answer)
            self.assertIn("FAIL sign-in", result.stdout, answer)

    def test_M10_AC17_the_web_app_answers_with_its_csp(self) -> None:
        result = self.smoke()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("PASS the web app answers with its CSP (200)", result.stdout)

    def test_M10_AC17_fails_without_the_web_app(self) -> None:
        for extra in (
            {"FAKE_WEB_CODE": "404"},
            {"FAKE_WEB_CSP": "x-other: 1"},
            {"FAKE_WEB_CSP": "content-security-policy: default-src 'none'; script-src 'self' 'unsafe-inline'"},
            {"FAKE_WEB_BODY": "<title>Other</title>"},
        ):
            result = self.smoke(**extra)
            self.assertNotEqual(result.returncode, 0, extra)
            self.assertIn("FAIL the web app", result.stdout, extra)

    def test_GH65_AC4_the_web_app_serves_inter(self) -> None:
        result = self.smoke()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("PASS the web app serves Inter as font/ttf (200)", result.stdout)

    def test_GH65_AC4_fails_without_the_font(self) -> None:
        for extra in ({"FAKE_FONT_CODE": "404"}, {"FAKE_FONT_TYPE": "content-type: text/plain"}):
            result = self.smoke(**extra)
            self.assertNotEqual(result.returncode, 0, extra)
            self.assertIn("FAIL the web app font", result.stdout, extra)

    def test_GH22_AC17_the_ios_app_routes(self) -> None:
        result = self.smoke()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("PASS the Apple file names the iOS app for passkeys (200 application/json)", result.stdout)
        self.assertIn("PASS the iOS app gets a passkey challenge (200)", result.stdout)
        self.assertIn("PASS an iOS passkey sign-in with a made-up answer is refused (403)", result.stdout)

    def test_GH22_AC17_the_android_app_routes(self) -> None:
        result = self.smoke()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        for line in (
            "PASS the Android file names the app with the Play certificates only (200 application/json)",
            "PASS the Android sign-in page says to go back to the app (200)",
            "PASS the Android app gets a passkey challenge (200)",
            "PASS an Android passkey sign-in with a made-up answer is refused (403)",
        ):
            self.assertIn(line, result.stdout)

    def test_GH22_AC17_fails_without_the_android_app_routes(self) -> None:
        upload = '[{"target":{"package_name":"com.nakamadevs.atode","sha256_cert_fingerprints":["46:36"]}}]'
        for extra, line in (
            ({"FAKE_LINKS_CODE": "404"}, "FAIL the Android file"),
            ({"FAKE_LINKS_BODY": upload}, "FAIL the Android file"),
            ({"FAKE_ANDROID_PAGE_CODE": "404"}, "FAIL the Android sign-in page"),
            ({"FAKE_ANDROID_PAGE_BODY": "<h1>code=abc</h1>"}, "FAIL the Android sign-in page"),
        ):
            result = self.smoke(**extra)
            self.assertNotEqual(result.returncode, 0, extra)
            self.assertIn(line, result.stdout, extra)

    def test_GH22_AC17_the_ios_hand_off_routes(self) -> None:
        result = self.smoke()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("PASS the Apple file gives /app/oauth/ios to the iOS app", result.stdout)
        self.assertIn("PASS the iOS sign-in page says to go back to the app (200)", result.stdout)

    def test_GH22_AC17_fails_without_the_ios_hand_off_routes(self) -> None:
        for extra, line in (
            ({"FAKE_APPLE_BODY": '{"webcredentials":{"apps":["SZP43QR59Q.com.nakamadevs.atode"]}}'}, "FAIL the Apple file gives"),
            ({"FAKE_APP_PAGE_CODE": "404"}, "FAIL the iOS sign-in page"),
            ({"FAKE_APP_PAGE_BODY": "<h1>code=abc</h1>"}, "FAIL the iOS sign-in page"),
        ):
            result = self.smoke(**extra)
            self.assertNotEqual(result.returncode, 0, extra)
            self.assertIn(line, result.stdout, extra)

    def test_GH22_AC17_takes_a_charset_on_the_apple_file(self) -> None:
        result = self.smoke(FAKE_APPLE_TYPE="application/json; charset=utf-8")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn(
            "PASS the Apple file names the iOS app for passkeys (200 application/json; charset=utf-8)",
            result.stdout,
        )

    def test_GH22_AC17_fails_without_the_ios_app(self) -> None:
        for extra, line in (
            ({"FAKE_APPLE_CODE": "404"}, "FAIL the Apple file"),
            ({"FAKE_APPLE_TYPE": "text/plain"}, "FAIL the Apple file"),
            ({"FAKE_APPLE_TYPE": "application/jsonp"}, "FAIL the Apple file"),
            ({"FAKE_APPLE_BODY": '{"webcredentials":{"apps":[]}}'}, "FAIL the Apple file"),
            ({"FAKE_OPTIONS_CODE": "400"}, "FAIL the iOS app gets"),
            ({"FAKE_OPTIONS_BODY": "{}"}, "FAIL the iOS app gets"),
            ({"FAKE_APP_PASSKEY_CODE": "200"}, "FAIL an iOS passkey sign-in"),
        ):
            result = self.smoke(**extra)
            self.assertNotEqual(result.returncode, 0, extra)
            self.assertIn(line, result.stdout, extra)

    def test_M7_AC9_fails_when_a_call_without_the_token_works(self) -> None:
        result = self.smoke(FAKE_NOAUTH_CODE="200")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("FAIL list with no token", result.stdout)

    def test_M7_AC9_fails_when_search_misses_the_saved_link(self) -> None:
        result = self.smoke(FAKE_SEARCH_DROPS="1")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("FAIL search with the token finds the saved link", result.stdout)
        # A link that was never found is not proved gone (GH64-AC7).
        self.assertIn("FAIL search no longer finds the smoke link", result.stdout)

    def test_GH64_AC7_an_answer_that_is_not_read_to_its_end_fails_both_checks(self) -> None:
        for extra in ({"FAKE_SEARCH_ENDLESS": "1"}, {"FAKE_SEARCH_CODE": "500"}):
            with self.subTest(extra):
                result = self.smoke(**extra)
                self.assertEqual(result.returncode, 1)
                for line in (
                    "FAIL the search for smoke links of earlier runs did not read every page",
                    "FAIL search with the token finds the saved link",
                    "FAIL search no longer finds the smoke link",
                    "PASS the smoke link is deleted with a tombstone (200)",
                ):
                    self.assertIn(line, result.stdout)

    def test_GH64_AC7_search_reads_each_page_with_the_cursor(self) -> None:
        result = self.smoke(FAKE_SEARCH_PAGES="1")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("PASS search with the token finds the saved link", result.stdout)
        self.assertIn('curl search "cursor":"next"', self.log.read_text())

    def test_GH77_AC28_each_feed_call_sends_a_build(self) -> None:
        result = self.smoke()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        log = self.log.read_text()
        self.assertIn("curl list", log)
        self.assertIn("curl search", log)
        self.assertNotIn("curl list with no build", log)

    def test_M7_AC10_never_prints_or_logs_the_token(self) -> None:
        result = self.smoke()
        self.assertNotIn(TOKEN, result.stdout + result.stderr)
        self.assertNotIn(TOKEN, self.log.read_text())
        self.assertIn("PASS no evidence file holds the token", result.stdout)

    def test_M7_AC10_fails_when_an_evidence_file_holds_the_token(self) -> None:
        (self.evidence / "leak.txt").write_text(f"oops {TOKEN}\n")
        result = self.smoke()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("FAIL an evidence file holds the token: leak.txt", result.stdout)
        self.assertNotIn(TOKEN, result.stdout + result.stderr)


if __name__ == "__main__":
    unittest.main()
