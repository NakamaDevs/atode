#!/bin/sh
# Check the link limit on the deployed Atode server (GH40-AC20).
#
# The limit of production is 250,000 links, so the check uses a test
# account with a limit of 3 (`account.maxLinks`). The owner's account, its
# limit, and its links stay as they are. The script:
#
# 1. makes a random token on this Mac, and inserts the test account
#    (`atode-quota-check`, no GitHub user, so nobody can sign in to it), one
#    client, and the SHA-256 hash of the token, with psql over ssh;
# 2. saves 3 links with one `save` call: the server must answer 200;
# 3. saves 1 more link: the server must answer 400 with LinkQuotaExceeded
#    and the limit 3, and `list` must still hold 3 links;
# 4. sends a tombstone of one link and a new link in one `update` call: the
#    server must answer 200, because the count does not grow;
# 5. deletes the links, the account, its client, and its token, also after
#    a failure.
#
# The token lives in a mode-600 file in a temporary directory, and only its
# hash goes to the VM. It is never printed. Last, the script checks that no
# file in the evidence directory holds the token.
#
# The output goes to stdout and to <evidence>/link-quota-deployed-output.txt.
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
limit=3
account=00000000-0000-4000-8000-000000004001
client=00000000-0000-4000-8000-000000004002
mkdir -p "$evidence"
out=$evidence/link-quota-deployed-output.txt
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
# For the same reason, do not run two checks at the same time. It succeeds
# only when the database then has no test account and none of its links.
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
      say "INFO the test account, its client, its token, and its links are deleted"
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
  *) echo "link-quota-deployed.sh: could not make a token." >&2; exit 1 ;;
esac
hash=$(printf '%s' "$token" | shasum -a 256 | cut -d' ' -f1)
printf 'Authorization: Bearer %s\n' "$token" >"$work/auth"
# For the leak check: grep reads the token from this file, so the token is
# never an argument of a process.
printf '%s\n' "$token" >"$work/token"

say "Atode link limit check of $url, $(date -u +%Y-%m-%dT%H:%M:%SZ)"

seeded=yes
if psql_on_vm >/dev/null <<SQL
BEGIN;
DELETE FROM link WHERE "accountId" = '$account';
DELETE FROM account WHERE id = '$account';
INSERT INTO account (id, "githubLogin", "createdAt", "maxLinks")
  VALUES ('$account', 'atode-quota-check', now(), $limit);
INSERT INTO client (id, "accountId", label, "createdAt")
  VALUES ('$client', '$account', 'GH-40 link limit check', now());
INSERT INTO api_token ("tokenHash", "clientId", "createdAt")
  VALUES ('$hash', '$client', now());
COMMIT;
SQL
then
  say "INFO made the test account with a limit of $limit links"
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
now=$(date -u +%Y-%m-%dT%H:%M:%S.000Z)
link() { # link <n>: the JSON of test link n
  printf '{"url":"https://atode-quota.example/%s/%s","normalizedUrl":"https://atode-quota.example/%s/%s","title":"Atode link limit check %s","savedAt":"%s","tags":[],"favorite":false,"source":"manual"}' \
    "$stamp" "$1" "$stamp" "$1" "$1" "$now"
}
state() { # state <n> <deletedAt or null>: the JSON of the state of link n
  printf '{"link":%s,"readChangedAt":"%s","archivedChangedAt":"%s","tagsChangedAt":"%s","favoriteChangedAt":"%s","deletedAt":%s}' \
    "$(link "$1")" "$now" "$now" "$now" "$now" "$2"
}
count_links() { # prints how many test links `list` returns
  code=$(call '{"cursor":null,"limit":500,"method":"list"}')
  if [ "$code" = 200 ]; then
    grep -o "\"url\":\"https://atode-quota.example/$stamp/" "$work/body" | wc -l | tr -d ' '
  else
    echo "error $code"
  fi
}

code=$(call '{"links":['"$(link 1),$(link 2),$(link 3)"'],"method":"save"}')
[ "$code" = 200 ] && ok=yes || ok=no
check "$ok" "save of $limit links works ($code)"
found=$(count_links)
[ "$found" = "$limit" ] && ok=yes || ok=no
check "$ok" "list holds $limit links ($found)"

code=$(call '{"links":['"$(link 4)"'],"method":"save"}')
if [ "$code" = 400 ] && grep -q 'LinkQuotaExceeded' "$work/body" &&
  grep -q "\"limit\":${limit}[,}]" "$work/body"; then
  check yes "save of 1 more link is refused with LinkQuotaExceeded and the limit $limit ($code)"
else
  check no "save of 1 more link answered $code, not 400 with LinkQuotaExceeded and the limit $limit"
fi
found=$(count_links)
[ "$found" = "$limit" ] && ok=yes || ok=no
check "$ok" "the refused call stored nothing: list holds $limit links ($found)"

later=$(date -u +%Y-%m-%dT%H:%M:%S.999Z)
code=$(call '{"states":['"$(state 1 "\"$later\""),$(state 4 null)"'],"method":"update"}')
[ "$code" = 200 ] && ok=yes || ok=no
check "$ok" "update with 1 delete and 1 new link works at the limit ($code)"
found=$(count_links)
[ "$found" = "$limit" ] && ok=yes || ok=no
check "$ok" "list still holds $limit links ($found)"

unset token
leaks=$(grep -rlF -f "$work/token" "$evidence" 2>/dev/null || true)
if [ -z "$leaks" ]; then
  check yes "no evidence file holds the token"
else
  check no "an evidence file holds the token: $(printf '%s\n' "$leaks" | sed 's|.*/||' | tr '\n' ' ' | sed 's/ $//')"
fi

if [ "$failed" -eq 0 ]; then say "Link limit check passed."; else say "Link limit check failed."; fi
exit "$failed"
