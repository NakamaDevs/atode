#!/bin/sh
# Check the merge of the atode namespace on the deployed Atode server
# (GH-83). The check uses a synthetic test account. The owner's account and
# its links stay as they are. The script:
#
# 1. makes a random token on this Mac, and inserts the test account
#    (`atode-merge-check`, no GitHub user, so nobody can sign in to it), one
#    client, and the SHA-256 hash of the token, with psql over ssh;
# 2. saves 1 synthetic link on atode-merge.example;
# 3. writes the atode namespace twice, as two devices: highlight a, then
#    highlight b with no highlight a. Both highlights must stay (GH83-AC1);
# 4. writes a tombstone of highlight a: it must win (GH83-AC2);
# 5. writes an older note: the answer must be `unchanged` (GH83-AC3);
# 6. deletes the link, the account, its client, and its token, also after a
#    failure.
#
# The token lives in a mode-600 file in a temporary directory, and only its
# hash goes to the VM. It is never printed. Last, the script checks that no
# file in the evidence directory holds the token.
#
# The output goes to stdout and to <evidence>/atode-merge-deployed-output.txt.
# scripts/atode-hosts.sh sets the public URL and the ssh host.
# ATODE_EVIDENCE_DIR (default build/evidence) exists for the tests.
# shellcheck source=/dev/null # scripts/atode-hosts.sh, read from this directory
. "$(dirname "$0")/atode-hosts.sh"
set -eu
umask 077
cd "$(git rev-parse --show-toplevel 2>/dev/null || pwd)"

url=$ATODE_PUBLIC_URL
host=$ATODE_DEPLOY_HOST
evidence=${ATODE_EVIDENCE_DIR:-build/evidence}
account=00000000-0000-4000-8000-000000008301
client=00000000-0000-4000-8000-000000008302
mkdir -p "$evidence"
out=$evidence/atode-merge-deployed-output.txt
work=$(mktemp -d)
: >"$out"
failed=0

say() {
  printf '%s\n' "$*" | tee -a "$out"
}
check() { # check <ok?> <text>
  if [ "$1" = yes ]; then say "PASS $2"; else say "FAIL $2"; failed=1; fi
}

psql_on_vm() { # runs the SQL on stdin in the production database
  ssh "$host" "cd atode/current && docker compose exec -T postgres psql --username atode --dbname atode --quiet --set ON_ERROR_STOP=1"
}

# The ids are fixed, so a run also removes what an earlier, broken run left.
# For the same reason, do not run two checks at the same time.
# shellcheck disable=SC2329 # cleanup calls it, and the EXIT trap calls cleanup
remove_account() {
  left=$(psql_on_vm <<SQL
DELETE FROM link WHERE "accountId" = '$account';
DELETE FROM account WHERE id = '$account';
\\pset tuples_only on
\\pset format unaligned
SELECT (SELECT count(*) FROM account WHERE id = '$account')
  + (SELECT count(*) FROM link WHERE "accountId" = '$account');
SQL
  ) || return 1
  [ "$(printf '%s' "$left" | tr -d '[:space:]')" = 0 ]
}

seeded=no
# shellcheck disable=SC2329 # the EXIT trap below calls it
cleanup() {
  status=$?
  if [ "$seeded" = yes ]; then
    if remove_account; then
      say "INFO the test account, its client, its token, and its link are deleted"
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
  *) echo "atode-merge-deployed.sh: could not make a token." >&2; exit 1 ;;
esac
hash=$(printf '%s' "$token" | shasum -a 256 | cut -d' ' -f1)
printf 'Authorization: Bearer %s\n' "$token" >"$work/auth"
# For the leak check: grep reads the token from this file, so the token is
# never an argument of a process.
printf '%s\n' "$token" >"$work/token"

say "Atode namespace merge check of $url, $(date -u +%Y-%m-%dT%H:%M:%SZ)"

seeded=yes
if psql_on_vm >/dev/null <<SQL
BEGIN;
DELETE FROM link WHERE "accountId" = '$account';
DELETE FROM account WHERE id = '$account';
INSERT INTO account (id, "githubLogin", "createdAt", "maxLinks")
  VALUES ('$account', 'atode-merge-check', now(), 10);
INSERT INTO client (id, "accountId", label, "createdAt")
  VALUES ('$client', '$account', 'GH-83 merge check', now());
INSERT INTO api_token ("tokenHash", "clientId", "createdAt")
  VALUES ('$hash', '$client', now());
COMMIT;
SQL
then
  say "INFO made the test account"
else
  say "FAIL could not make the test account on $host"
  exit 1
fi

call() { # call <json body>; prints the HTTP code, body in $work/body
  curl --silent --show-error --max-time 30 --output "$work/body" \
    --write-out '%{http_code}' --header "@$work/auth" \
    --header 'Content-Type: application/json' --data "$1" "$url/link" || true
}

stamp=$(date -u +%Y%m%dT%H%M%SZ)
key="https://atode-merge.example/$stamp"
now=$(date -u +%Y-%m-%dT%H:%M:%S.000Z)

put() { # put <atode value as JSON>: one putAttributes call for the link
  call "$(jq -cn --arg key "$key" --arg value "$1" \
    '{method: "putAttributes", updates: [{normalizedUrl: $key, namespace: "atode", value: $value}]}')"
}
stored() { # prints the stored atode value of the link as JSON, or nothing
  code=$(call '{"cursor":null,"limit":500,"method":"list"}')
  [ "$code" = 200 ] || return 0
  jq -c --arg key "$key" \
    '.links[] | select(.normalizedUrl == $key) | .customAttributes | fromjson | .atode' \
    "$work/body"
}

code=$(call "$(jq -cn --arg key "$key" --arg now "$now" \
  '{method: "save", links: [{url: $key, normalizedUrl: $key, title: "Atode merge check", savedAt: $now, tags: [], favorite: false, source: "manual"}]}')")
[ "$code" = 200 ] && ok=yes || ok=no
check "$ok" "save of 1 synthetic link works ($code)"

a='{"highlights":[{"id":"h00000000000000a1","content":"Synthetic line of device A.","createdAt":"2026-12-15T09:00:00.000Z"}]}'
b='{"highlights":[{"id":"h00000000000000b1","content":"Synthetic line of device B.","createdAt":"2026-12-15T09:05:00.000Z"}]}'
code=$(put "$a")
[ "$code" = 200 ] && grep -q '"updated"' "$work/body" && ok=yes || ok=no
check "$ok" "device A writes highlight a: updated ($code)"
code=$(put "$b")
[ "$code" = 200 ] && grep -q '"updated"' "$work/body" && ok=yes || ok=no
check "$ok" "device B writes highlight b with no highlight a: updated ($code)"
ids=$(stored | jq -r '[.highlights[] | select(.content != null) | .id] | join(",")' 2>/dev/null || true)
[ "$ids" = "h00000000000000a1,h00000000000000b1" ] && ok=yes || ok=no
check "$ok" "GH83-AC1: both highlights stay ($ids)"
source=$(stored | jq -r '.source' 2>/dev/null || true)
[ "$source" = atode ] && ok=yes || ok=no
check "$ok" "the server sets source atode ($source)"

gone='{"note":"Synthetic later note.","noteChangedAt":"2026-12-15T09:10:00.000Z","highlights":[{"id":"h00000000000000a1","deletedAt":"2026-12-15T09:10:00.000Z"}]}'
code=$(put "$gone")
[ "$code" = 200 ] && grep -q '"updated"' "$work/body" && ok=yes || ok=no
check "$ok" "a tombstone of highlight a and a later note: updated ($code)"
value=$(stored || true)
dead=$(printf '%s' "$value" | jq -r '[.highlights[] | select(.deletedAt != null) | .id] | join(",")' 2>/dev/null || true)
live=$(printf '%s' "$value" | jq -r '[.highlights[] | select(.content != null) | .id] | join(",")' 2>/dev/null || true)
note=$(printf '%s' "$value" | jq -r '.note' 2>/dev/null || true)
[ "$dead" = h00000000000000a1 ] && [ "$live" = h00000000000000b1 ] &&
  [ "$note" = "Synthetic later note." ] && ok=yes || ok=no
check "$ok" "GH83-AC2: the tombstone and the later note win (deleted $dead, live $live)"

older='{"note":"Synthetic older note.","noteChangedAt":"2026-12-15T09:01:00.000Z"}'
code=$(put "$older")
[ "$code" = 200 ] && grep -q '"unchanged"' "$work/body" && ok=yes || ok=no
check "$ok" "GH83-AC3: an older note is unchanged ($code)"
note=$(stored | jq -r '.note' 2>/dev/null || true)
[ "$note" = "Synthetic later note." ] && ok=yes || ok=no
check "$ok" "the later note stays ($note)"

unset token
leaks=$(grep -rlF -f "$work/token" "$evidence" 2>/dev/null || true)
if [ -z "$leaks" ]; then
  check yes "no evidence file holds the token"
else
  check no "an evidence file holds the token: $(printf '%s\n' "$leaks" | sed 's|.*/||' | tr '\n' ' ' | sed 's/ $//')"
fi

if [ "$failed" -eq 0 ]; then say "Merge check passed."; else say "Merge check failed."; fi
exit "$failed"
