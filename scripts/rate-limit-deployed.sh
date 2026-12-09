#!/bin/sh
# Check the M9 limits on the deployed Atode server (M9-AC21 to AC23).
#
# One ssh session runs the requests on the VM, through the public URL. So
# the client IP that the server sees is the VM's outgoing address, never the
# owner's address, and the owner is not locked out. On the VM it:
#
# 1. sends a burst of GET /livez with no token, in parallel: some must get
#    429 with Retry-After (the IP limit). The burst stays under the bot
#    block score, so the VM address is not blocked;
# 2. waits for the IP window to end, then sends wrong atode_ tokens: the
#    first 10 must get 401, and later ones 429 with Retry-After (the failed
#    authentication limit, which then holds for 10 minutes);
# 3. reads the M9 log lines of the server since the start.
#
# On the VM, the public name resolves to the VM's private address, where
# nothing listens on 443. So the Mac resolves the public address, and curl
# on the VM connects to it with --resolve. The request still goes through
# the exe.dev proxy.
#
# Every request sends a forged `X-Forwarded-For`. The log lines must show
# one client IP that is not the forged value, not the Docker gateway, and
# not loopback. The wrong tokens are random and are never printed.
#
# The output goes to stdout and to <evidence>/rate-limit-deployed-output.txt.
# scripts/atode-hosts.sh sets the public URL and the ssh host.
# ATODE_EVIDENCE_DIR, ATODE_RATE_BURST
# (default 610), and ATODE_RATE_PARALLEL (default 16) exist for the tests.
# shellcheck source=/dev/null # scripts/atode-hosts.sh, read from this directory
. "$(dirname "$0")/atode-hosts.sh"
set -eu
umask 077
cd "$(git rev-parse --show-toplevel 2>/dev/null || pwd)"

url=$ATODE_PUBLIC_URL
host=$ATODE_DEPLOY_HOST
evidence=${ATODE_EVIDENCE_DIR:-build/evidence}
burst=${ATODE_RATE_BURST:-610}
parallel=${ATODE_RATE_PARALLEL:-16}
forged=203.0.113.66
bad_tokens=12
auth_limit=10
mkdir -p "$evidence"
out=$evidence/rate-limit-deployed-output.txt
work=$(mktemp -d)
raw=$work/raw
public=
: >"$raw"
failed=0

# GH-31: the repository is public, and the client IP can be a person's. Every
# line goes to $raw first. At exit, each known address becomes a label, any
# other IPv4 address becomes <ip>, and only that text reaches $out and stdout.
# shellcheck disable=SC2329 # finish uses it, and the EXIT trap runs finish.
ip_pattern() { printf '%s' "$1" | sed 's/[.]/[.]/g'; }
# shellcheck disable=SC2329 # the EXIT trap runs it.
finish() {
  client=$(sed -n 's/^LOG .*"ip":"\([^"]*\)".*/\1/p' "$work/remote" 2>/dev/null | head -n 1)
  set --
  for pair in "$client=<client-ip>" "$forged=<forged-ip>" "$public=<proxy-ip>"; do
    [ -n "${pair%%=*}" ] && set -- "$@" -e "s/$(ip_pattern "${pair%%=*}")/${pair#*=}/g"
  done
  sed "$@" -e 's/[0-9]\{1,3\}[.][0-9]\{1,3\}[.][0-9]\{1,3\}[.][0-9]\{1,3\}/<ip>/g' "$raw" >"$out"
  cat "$out"
  rm -rf "$work"
}
trap finish EXIT

say() {
  printf '%s\n' "$*" >>"$raw"
}
check() { # check <ok?> <text>
  if [ "$1" = yes ]; then say "PASS $2"; else say "FAIL $2"; failed=1; fi
}

say "Atode rate limit check of $url from the VM $host, $(date -u +%Y-%m-%dT%H:%M:%SZ)"

name=${url#*://}
name=${name%%/*}
public=$(dig +short "$name" A 2>/dev/null | grep -E '^[0-9]+([.][0-9]+){3}$' | tail -n 1 || true)
if [ -z "$public" ]; then
  check no "no public address for $name; check the DNS"
  say "Rate limit check failed."
  exit 1
fi
say "INFO $name resolves to $public; curl on the VM connects there"

# The remote part. Its lines: PROBE <code> <retry-after>,
# BURST <count> <code> <retry|->, WAIT <seconds>,
# BAD <n> <code> <retry-after>, and LOG <M9 log line>.
#
# The exe.dev proxy allows about one POST each second for each source,
# after a first burst of 10 to 30, and answers its own 429 with no
# Retry-After. It does not limit GET. So the burst is GET /livez, which
# the IP limit counts too, and the wrong tokens go one at a time, sent
# again after a proxy 429.
#
# The burst is the IP limit plus 10 requests, so about 10 answers get 429:
# 20 bot points, under the block score. Then the script waits for the IP
# window to end before it sends the wrong tokens. A probe that does not get
# 200 means an earlier run still limits the VM address; then nothing more
# is sent.
remote=$(cat <<'REMOTE'
set -eu
w=$(mktemp -d)
trap 'rm -rf "$w"' EXIT
since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
list='{"cursor":null,"limit":1,"method":"list"}'
probe=$(curl --silent --max-time 10 --resolve "$RESOLVE" --output /dev/null \
  --write-out '%{http_code} %header{retry-after}' \
  --header "X-Forwarded-For: $FORGED" "$URL/livez" || echo 000)
echo "PROBE $probe"
if [ "${probe%% *}" != 200 ]; then exit 0; fi
i=0
while [ "$i" -lt "$BURST" ]; do i=$((i + 1)); echo "$i"; done |
  xargs -P "$PARALLEL" -I{} curl --silent --max-time 10 --resolve "$RESOLVE" --output /dev/null \
    --write-out '%{http_code} %header{retry-after}\n' \
    --header "X-Forwarded-For: $FORGED" "$URL/livez" >"$w/burst" || true
# One line for each answer: the code, and "retry" when Retry-After is a number.
awk '{ print $1, ($2 ~ /^[0-9]+$/ ? "retry" : "-") }' "$w/burst" | sort | uniq -c |
  awk '{ print "BURST", $1, $2, $3 }'
wait=$(awk '$1 == 429 && $2 ~ /^[0-9]+$/ && $2 > m { m = $2 } END { print m + 1 }' "$w/burst")
echo "WAIT $wait"
sleep "$wait"
i=0
while [ "$i" -lt "$BAD" ]; do
  i=$((i + 1))
  bad="atode_$(head -c 32 /dev/urandom | base64 | tr '+/' '-_' | tr -d '=\n' | cut -c1-43)"
  try=0
  while :; do
    try=$((try + 1))
    sleep 1.5
    line=$(curl --silent --max-time 10 --resolve "$RESOLVE" --output /dev/null \
      --write-out '%{http_code} %header{retry-after}' \
      --header "Authorization: Bearer $bad" --header "X-Forwarded-For: $FORGED" \
      --header 'Content-Type: application/json' --data "$list" "$URL/link" || echo 000)
    # A 429 with no Retry-After is the proxy's. The server never saw it.
    if [ "$line" != "429 " ] || [ "$try" -ge 5 ]; then break; fi
    sleep 2
  done
  echo "BAD $i $line"
done
unset bad
cd atode/current
docker compose logs --no-log-prefix --since "$since" server 2>/dev/null |
  grep -E '"event":"(rate_limited|bot_score|bot_blocked)"' | sed 's/^/LOG /' || true
REMOTE
)

# shellcheck disable=SC2029 # expanded here on purpose; no secret in it.
if ! ssh "$host" "URL='$url' RESOLVE='$name:443:$public' FORGED='$forged' BAD='$bad_tokens' BURST='$burst' PARALLEL='$parallel'; export URL RESOLVE FORGED BAD BURST PARALLEL; $remote" >"$work/remote"; then
  say "FAIL the remote part did not finish"
  failed=1
fi
cat "$work/remote" >>"$raw"

probe=$(sed -n 's/^PROBE //p' "$work/remote")
if [ "${probe%% *}" != 200 ]; then
  wait=${probe#* }
  check no "the VM address is still limited from an earlier run; wait ${wait:-600} s, or restart the server"
  say "Rate limit check failed."
  exit 1
fi

# M9-AC22: the first wrong tokens get 401, later ones 429 with Retry-After.
early=$(awk -v n="$auth_limit" '$1 == "BAD" && $2 <= n && $3 != 401' "$work/remote" | wc -l | tr -d ' ')
total_early=$(awk -v n="$auth_limit" '$1 == "BAD" && $2 <= n' "$work/remote" | wc -l | tr -d ' ')
[ "$total_early" = "$auth_limit" ] && [ "$early" = 0 ] && ok=yes || ok=no
check "$ok" "the first $auth_limit wrong tokens get 401"
late=$(awk -v n="$auth_limit" '$1 == "BAD" && $2 > n && $3 == 429 && $4 ~ /^[0-9]+$/' "$work/remote" | wc -l | tr -d ' ')
[ "$late" -gt 0 ] && ok=yes || ok=no
check "$ok" "later wrong tokens get 429 with Retry-After ($late of $((bad_tokens - auth_limit)))"

# M9-AC21: the burst gets 429 with Retry-After.
limited=$(awk '$1 == "BURST" && $3 == 429 && $4 == "retry" { s += $2 } END { print s + 0 }' "$work/remote")
[ "$limited" -gt 0 ] && ok=yes || ok=no
check "$ok" "the burst gets 429 with Retry-After ($limited of $burst)"

# M9-AC23: the log lines show one real client IP.
ips=$(sed -n 's/^LOG .*"ip":"\([^"]*\)".*/\1/p' "$work/remote" | sort -u)
count=$(printf '%s\n' "$ips" | grep -c . || true)
ip=$(printf '%s\n' "$ips" | head -n 1)
case $ip in
  "$forged" | 172.1[6-9].* | 172.2[0-9].* | 172.3[01].* | 127.* | ::1 | "") ok=no ;;
  *) ok=yes ;;
esac
grep -q '^LOG .*"scope":"ip"' "$work/remote" || ok=no
grep -q '^LOG .*"scope":"auth"' "$work/remote" || ok=no
[ "$count" = 1 ] || ok=no
check "$ok" "the M9 log lines show the client IP ${ip:-none}, which matched the caller (not $forged, not the Docker gateway)"

if [ "$failed" -eq 0 ]; then say "Rate limit check passed."; else say "Rate limit check failed."; fi
exit "$failed"
