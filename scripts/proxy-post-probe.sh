#!/bin/sh
# Measure the exe.dev proxy limit with real, successful POSTs (GH38-AC1,
# GH38-AC2).
#
# The proxy limits POSTs for each source address. This probe finds out
# whether the limit also counts calls that the server answers with 200. It
# uses a test account, so the owner's account and links stay as they are:
#
# 1. makes a random token on this Mac, and inserts the test account
#    (`atode-proxy-probe`, no GitHub user, so nobody can sign in to it), one
#    client, and the SHA-256 hash of the token, with psql over ssh;
# 2. sends ATODE_PROBE_CALLS (default 50) `save` calls of one link each, one
#    right after the other, and records the status of each and the second it
#    ended;
# 3. keeps the headers of the first 429: does it allow the extension's
#    origin (Access-Control-Allow-Origin), and does it have Retry-After?
#    Each call sends an Origin header, as the extension does. The body tells
#    the proxy's 429 from the M9 guard's;
# 4. deletes the links, the account, its client, and its token, also after a
#    failure.
#
# It fails only when a call gets a status that is not 200 or 429, when the
# test account cannot be made or deleted, or when an evidence file holds the
# token. The token lives in a mode-600 file in a temporary directory, and
# only its hash goes to the VM. It is never printed.
#
# The output goes to stdout and to <evidence>/proxy-post-probe-output.txt.
# It holds no IP address. scripts/atode-hosts.sh sets the public URL and the
# ssh host. ATODE_EVIDENCE_DIR (default build/evidence) exists for the tests.
# shellcheck source=/dev/null # scripts/atode-hosts.sh, read from this directory
. "$(dirname "$0")/atode-hosts.sh"
set -eu
umask 077
cd "$(git rev-parse --show-toplevel 2>/dev/null || pwd)"

url=$ATODE_PUBLIC_URL
host=$ATODE_DEPLOY_HOST
evidence=${ATODE_EVIDENCE_DIR:-build/evidence}
calls=${ATODE_PROBE_CALLS:-50}
account=00000000-0000-4000-8000-000000004101
client=00000000-0000-4000-8000-000000004102
origin=chrome-extension://atodeproxyprobe
mkdir -p "$evidence"
out=$evidence/proxy-post-probe-output.txt
work=$(mktemp -d)
: >"$out"
failed=0

say() {
  printf '%s\n' "$*" | tee -a "$out"
}

psql_on_vm() { # runs the SQL on stdin in the production database
  ssh "$host" "cd atode/current && docker compose exec -T postgres psql --username atode --dbname atode --quiet --set ON_ERROR_STOP=1"
}

# The ids are fixed, so a run also removes what an earlier, broken run left.
# Do not run two probes at the same time.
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
  *) echo "proxy-post-probe.sh: could not make a token." >&2; exit 1 ;;
esac
hash=$(printf '%s' "$token" | shasum -a 256 | cut -d' ' -f1)
printf 'Authorization: Bearer %s\n' "$token" >"$work/auth"
printf '%s\n' "$token" >"$work/token"
unset token

say "Atode proxy POST probe of $url, $(date -u +%Y-%m-%dT%H:%M:%SZ), $calls calls"

seeded=yes
if psql_on_vm >/dev/null <<SQL
BEGIN;
DELETE FROM link WHERE "accountId" = '$account';
DELETE FROM account WHERE id = '$account';
INSERT INTO account (id, "githubLogin", "createdAt")
  VALUES ('$account', 'atode-proxy-probe', now());
INSERT INTO client (id, "accountId", label, "createdAt")
  VALUES ('$client', '$account', 'GH-38 proxy probe', now());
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

stamp=$(date -u +%Y%m%dT%H%M%SZ)
now=$(date -u +%Y-%m-%dT%H:%M:%S.000Z)
start=$(date +%s)
ok=0
refused=0
other=0
first_refused=
first_refused_at=
: >"$work/results"
n=1
while [ "$n" -le "$calls" ]; do
  body='{"links":[{"url":"https://atode-probe.example/'"$stamp/$n"'","normalizedUrl":"https://atode-probe.example/'"$stamp/$n"'","title":"Atode proxy probe '"$n"'","savedAt":"'"$now"'","tags":[],"favorite":false,"source":"manual"}],"method":"save"}'
  code=$(curl --silent --show-error --max-time 30 --output "$work/body" \
    --dump-header "$work/headers" --write-out '%{http_code}' \
    --header "@$work/auth" --header "Origin: $origin" \
    --header 'Content-Type: application/json' --data "$body" "$url/link" ||
    true)
  at=$(($(date +%s) - start))
  case $code in
    200) ok=$((ok + 1)) ;;
    429)
      refused=$((refused + 1))
      if [ -z "$first_refused" ]; then
        first_refused=$n
        first_refused_at=$at
        cp "$work/headers" "$work/first-429-headers"
        cp "$work/body" "$work/first-429-body"
      fi
      ;;
    *) other=$((other + 1)) ;;
  esac
  printf '%s %s %s\n' "$n" "$code" "$at" >>"$work/results"
  say "call $n: $code after $at s"
  n=$((n + 1))
done
end=$(($(date +%s) - start))

say "Status counts: 200: $ok, 429: $refused, other: $other"
if [ -z "$first_refused" ]; then
  say "First 429: none in $calls calls"
else
  say "First 429: call $first_refused, $first_refused_at s after the start"
  after=$((calls - first_refused + 1))
  passed=$(awk -v from="$first_refused" '$1 >= from && $2 == 200' "$work/results" | wc -l | tr -d ' ')
  span=$((end - first_refused_at))
  rate=$(awk -v p="$passed" -v s="$span" 'BEGIN { if (s > 0) printf "%.1f", p / s; else printf "n/a" }')
  say "Passing rate after the first 429: $passed of $after calls in $span s ($rate each second)"
  header() { # header <name>: its value in the first 429, or "none"
    value=$(tr -d '\r' <"$work/first-429-headers" | grep -i "^$1:" | head -n 1 | cut -d: -f2- | sed 's/^ *//')
    printf '%s' "${value:-none}"
  }
  say "First 429 headers: Retry-After $(header retry-after), Access-Control-Allow-Origin $(header access-control-allow-origin)"
  case $(cat "$work/first-429-body") in
    'Too Many Requests'*) kind="Too Many Requests (the exe.dev proxy)" ;;
    'Too many requests. Try again later.'*) kind="the M9 guard of the Atode server" ;;
    *) kind="not known: $(head -c 80 "$work/first-429-body" | tr -d '\r\n')" ;;
  esac
  say "First 429 body: $kind"
fi
if [ "$other" -gt 0 ]; then
  say "FAIL $other calls got a status that is not 200 or 429"
  failed=1
fi

leaks=$(grep -rlF -f "$work/token" "$evidence" 2>/dev/null || true)
if [ -z "$leaks" ]; then
  say "PASS no evidence file holds the token"
else
  say "FAIL an evidence file holds the token: $(printf '%s\n' "$leaks" | sed 's|.*/||' | tr '\n' ' ' | sed 's/ $//')"
  failed=1
fi

if [ "$failed" -eq 0 ]; then say "Proxy probe ended."; else say "Proxy probe failed."; fi
exit "$failed"
