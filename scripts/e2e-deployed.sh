#!/bin/sh
# Run the M5 E2E against the deployed server (M7-AC11) in a test account
# (GH-61).
#
# The run saves links, so it never uses the token of a person: the apps of
# that person would sync the links. The script:
#
# 1. makes a random token on this Mac, and inserts the test account
#    (`atode-e2e-deployed`, no GitHub user, so nobody can sign in to it), one
#    client, and the SHA-256 hash of the token, with psql over ssh. The
#    client has the hash as its seed hash: the extension trades a token for
#    a device session (GH-54), and the server deletes a traded token, but
#    not the token of a seed hash. The harness needs the token for the
#    whole run;
# 2. runs scripts/e2e.sh with ATODE_E2E_SERVER_URL set and the token in
#    ATODE_E2E_TOKEN, an environment variable of the E2E run only. The
#    harness refuses a token of another account, stops and starts the server
#    service over ssh for the offline check, and deletes the links the run
#    saved;
#    The same step makes a random web session value and inserts its hash in
#    web_session, so the web app can sign in to the test account
#    (GH69-AC16). The value goes to the run in ATODE_E2E_WEB_SESSION;
#    Then packages/atode_cli/tool/find_check.dart seeds a few synthetic
#    links in the test account, and checks each search and filter of
#    link.find through AtodeService.findLinks (GH97-AC22 to AC24). It gets
#    the token in ATODE_TOKEN and a scratch ATODE_HOME, and prints counts
#    and times only;
# 3. fails when any evidence file holds the token or the web session value
#    (M7-AC10, GH69-AC16);
# 4. deletes the links of the test account, the account, its client, its
#    token, and its web session, also after a failure or a signal.
#
# The token lives in a mode-600 file in a temporary directory, and only its
# hash goes to the VM. It is never printed. The output goes to
# <evidence>/e2e-deployed-output.txt.
#
# scripts/atode-hosts.sh sets the public URL and the ssh host.
# ATODE_EVIDENCE_DIR (default build/evidence), ATODE_E2E_SCRIPT (default
# scripts/e2e.sh), and ATODE_FIND_CHECK (default: dart run of
# tool/find_check.dart) exist for the tests.
# shellcheck source=/dev/null # scripts/atode-hosts.sh, read from this directory
. "$(dirname "$0")/atode-hosts.sh"
set -eu
umask 077
cd "$(git rev-parse --show-toplevel 2>/dev/null || pwd)"

host=$ATODE_DEPLOY_HOST
evidence=${ATODE_EVIDENCE_DIR:-build/evidence}
e2e=${ATODE_E2E_SCRIPT:-scripts/e2e.sh}
# The same ids as e2eAccountId in e2e/lib/atode_server_harness.dart.
account=00000000-0000-4000-8000-000000006101
client=00000000-0000-4000-8000-000000006102
mkdir -p "$evidence"
out=$evidence/e2e-deployed-output.txt
# A new file for each run: e2e:find:deployed runs no E2E that would write it.
: >"$out"
work=$(mktemp -d)

find_check() { # runs tool/find_check.dart, or the fake of the tests
  if [ -n "${ATODE_FIND_CHECK:-}" ]; then
    "$ATODE_FIND_CHECK" "$@"
  else
    (cd packages/atode_cli && dart run tool/find_check.dart "$@")
  fi
}

say() {
  printf '%s\n' "$*" | tee -a "$out"
}

psql_on_vm() { # runs the SQL on stdin in the production database
  ssh "$host" "cd atode/current && docker compose exec -T postgres psql --username atode --dbname atode --quiet --set ON_ERROR_STOP=1"
}

# The ids are fixed, so a run also removes what an earlier, broken run left.
# For the same reason, do not run two deployed E2E runs at the same time. It
# succeeds only when the database then has no test account and none of its
# links.
# shellcheck disable=SC2329 # cleanup calls it, and the EXIT trap calls cleanup
remove_account() {
  left=$(psql_on_vm <<SQL
DELETE FROM link WHERE "accountId" = '$account';
DELETE FROM account WHERE id = '$account';
\\pset tuples_only on
\\pset format unaligned
SELECT (SELECT count(*) FROM account WHERE id = '$account')
  + (SELECT count(*) FROM link WHERE "accountId" = '$account')
  + (SELECT count(*) FROM web_session WHERE "accountId" = '$account');
SQL
  ) || return 1
  [ "$(printf '%s' "$left" | tr -d '[:space:]')" = 0 ]
}

seeded=no
# shellcheck disable=SC2329 # the EXIT trap below calls it
cleanup() {
  status=$?
  trap '' HUP INT TERM
  if [ "$seeded" = yes ]; then
    if remove_account; then
      say "INFO the test account, its client, its token, its web session, and its links are deleted"
    else
      say "WARN could not delete the test account; delete account $account and its links by hand"
      status=1
    fi
  fi
  rm -rf "$work"
  exit "$status"
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM

token="atode_$(head -c 32 /dev/urandom | base64 | tr '+/' '-_' | tr -d '=\n' | cut -c1-43)"
case $token in
  atode_???????????????????????????????????????????) ;;
  *) echo "e2e-deployed.sh: could not make a token." >&2; exit 1 ;;
esac
hash=$(printf '%s' "$token" | shasum -a 256 | cut -d' ' -f1)
# The web session value has the form of the server's own values: 32 random
# bytes in base64url, without padding (GH69-AC16).
session=$(head -c 32 /dev/urandom | base64 | tr '+/' '-_' | tr -d '=\n' | cut -c1-43)
case $session in
  ???????????????????????????????????????????) ;;
  *) echo "e2e-deployed.sh: could not make a web session." >&2; exit 1 ;;
esac
session_hash=$(printf '%s' "$session" | shasum -a 256 | cut -d' ' -f1)
# For the leak check: grep reads the token from this file, so the token is
# never an argument of a process.
printf '%s\n' "$token" >"$work/token"
printf '%s\n' "$session" >"$work/session"

seeded=yes
if psql_on_vm >/dev/null <<SQL
BEGIN;
DELETE FROM link WHERE "accountId" = '$account';
DELETE FROM account WHERE id = '$account';
INSERT INTO account (id, "githubLogin", "createdAt")
  VALUES ('$account', 'atode-e2e-deployed', now());
INSERT INTO client (id, "accountId", label, "createdAt", "seedHash")
  VALUES ('$client', '$account', 'GH-61 deployed E2E', now(), '$hash');
INSERT INTO api_token ("tokenHash", "clientId", "createdAt")
  VALUES ('$hash', '$client', now());
INSERT INTO web_session ("sessionHash", "accountId", "createdAt")
  VALUES ('$session_hash', '$account', now());
COMMIT;
SQL
then
  :
else
  : >"$out"
  say "FAIL could not make the test account on $host"
  exit 1
fi

set +e
ATODE_E2E_TOKEN=$token ATODE_E2E_WEB_SESSION=$session \
  ATODE_E2E_SERVER_URL="$ATODE_PUBLIC_URL/" \
  ATODE_E2E_SSH_HOST=$host ATODE_E2E_OUTPUT=$out "$e2e"
status=$?

# GH-97: link.find in the test account. The seed SQL names the test account
# in each statement; the cleanup deletes the links and, by the foreign key,
# their article text.
mkdir -p "$work/home"
if find_check seed-sql "$account" "$client" >"$work/find-seed.sql" \
  && psql_on_vm >/dev/null <"$work/find-seed.sql" \
  && ATODE_HOME="$work/home" ATODE_TOKEN=$token \
    find_check check "$ATODE_PUBLIC_URL/" >"$work/find-check.txt" 2>&1; then
  find_status=0
else
  find_status=1
fi
ATODE_REDACT=$token sh scripts/redact.sh <"$work/find-check.txt" 2>/dev/null | tee -a "$out" || true
if [ "$find_status" = 0 ]; then
  say "PASS link.find check"
else
  say "FAIL link.find check"
  status=1
fi
# The evidence has the redacted lines only, so the leak check of the
# evidence below cannot see a token that the check printed. Check the raw
# output here.
if grep -qF -f "$work/token" "$work/find-check.txt"; then
  say "FAIL the link.find check output holds the token"
  status=1
fi
set -e
unset token session

leaks=$(grep -rlF -f "$work/token" -- "$evidence" 2>/dev/null || true)
if [ -z "$leaks" ]; then
  say "PASS no evidence file holds the token"
else
  say "FAIL an evidence file holds the token: $(printf '%s\n' "$leaks" | sed 's|.*/||' | tr '\n' ' ' | sed 's/ $//')"
  status=1
fi

leaks=$(grep -rlF -f "$work/session" -- "$evidence" 2>/dev/null || true)
if [ -z "$leaks" ]; then
  say "PASS no evidence file holds the web session"
else
  say "FAIL an evidence file holds the web session: $(printf '%s\n' "$leaks" | sed 's|.*/||' | tr '\n' ' ' | sed 's/ $//')"
  status=1
fi
exit "$status"
