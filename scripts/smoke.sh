#!/bin/sh
# Smoke-check the deployed Atode server (M7-AC9, M7-AC10, M8-AC20,
# GH13-AC1 to GH13-AC3, GH53-AC36).
#
# Calls the public API: `list` with no token, a wrong token, and an unknown
# atode_ token must be refused (401); /auth/github/start must redirect to
# GitHub, or answer 503 before the OAuth App exists; `save` with the token
# (the migrated client's) must work, and `list` must then hold
# the saved link. The token comes over ssh into a variable and a mode-600
# header file, and is never printed. The smoke link
# (https://atode-smoke.example/<time>) is deleted from the database
# afterwards, so it does not reach the owner's extension. A client that
# syncs during the run can still get it.
#
# It checks that `ssh exe.dev share show` marks only port 8080 public.
# Last, it checks that no file in the evidence directory holds the token.
# The output goes to stdout and to <evidence>/smoke-output.txt.
#
# scripts/atode-hosts.sh sets the public URL and the ssh host.
# ATODE_EVIDENCE_DIR (default
# build/evidence) exist for the tests.
# shellcheck source=/dev/null # scripts/atode-hosts.sh, read from this directory
. "$(dirname "$0")/atode-hosts.sh"
set -eu
umask 077
cd "$(git rev-parse --show-toplevel 2>/dev/null || pwd)"

url=$ATODE_PUBLIC_URL
host=$ATODE_DEPLOY_HOST
evidence=${ATODE_EVIDENCE_DIR:-build/evidence}
mkdir -p "$evidence"
out=$evidence/smoke-output.txt
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
: >"$out"
failed=0

say() {
  printf '%s\n' "$*" | tee -a "$out"
}
check() { # check <ok?> <text>
  if [ "$1" = yes ]; then say "PASS $2"; else say "FAIL $2"; failed=1; fi
}

token=$(ssh "$host" cat atode/shared/api-token)
case $token in
  ????????????????????????????????*) ;;
  *) echo "smoke.sh: could not read the API token from $host." >&2; exit 1 ;;
esac
printf 'Authorization: Bearer %s\n' "$token" >"$work/good"
printf 'Authorization: Bearer %s\n' "not-the-token-but-long-enough-0123456789" >"$work/wrong"
# A well-formed atode_ token that no client holds (M8-AC20).
unknown="atode_$(head -c 32 /dev/urandom | base64 | tr '+/' '-_' | tr -d '=\n' | cut -c1-43)"
printf 'Authorization: Bearer %s\n' "$unknown" >"$work/unknown"
printf 'X-Atode-Smoke: 1\n' >"$work/none"

# A refusal is 401, or 429 once the M9 failure limit of the client IP is
# reached: four smoke runs in 10 minutes reach it (M9-AC24).
refused() { [ "$1" = 401 ] || [ "$1" = 429 ]; }

call() { # call <header file> <json body>; prints the HTTP code, body in $work/body
  curl --silent --show-error --output "$work/body" --write-out '%{http_code}' \
    --header "@$work/$1" --header 'Content-Type: application/json' \
    --data "$2" "$url/link" || true
}

stamp=$(date -u +%Y%m%dT%H%M%SZ)
smoke_url="https://atode-smoke.example/$stamp"
now=$(date -u +%Y-%m-%dT%H:%M:%S.000Z)

say "Atode smoke check of $url, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
list='{"cursor":null,"limit":500,"method":"list"}'

code=$(call none "$list")
refused "$code" && ok=yes || ok=no
check "$ok" "list with no token is refused ($code)"

code=$(call wrong "$list")
refused "$code" && ok=yes || ok=no
check "$ok" "list with a wrong token is refused ($code)"

code=$(call unknown "$list")
refused "$code" && ok=yes || ok=no
check "$ok" "list with an unknown atode_ token is refused ($code)"

# The web app on the same origin, with exactly its CSP (M10-AC17, M10-AC4).
web_csp="default-src 'none'; script-src 'self'; style-src 'self'; img-src 'self'; font-src 'self'; connect-src 'self'; form-action 'self'; base-uri 'none'; frame-ancestors 'none'"
web=$(curl --silent --show-error --max-time 10 --output "$work/page" \
  --dump-header "$work/page-headers" --write-out '%{http_code}' "$url/" || true)
csp=$(tr -d '\r' <"$work/page-headers" | sed -n 's/^[Cc]ontent-[Ss]ecurity-[Pp]olicy: //p')
if [ "$web" = 200 ] && [ "$csp" = "$web_csp" ] &&
  grep -q '<title>Atode</title>' "$work/page"; then
  check yes "the web app answers with its CSP ($web)"
else
  check no "the web app answered $web without its page or its CSP"
fi

# The web app serves Inter from its own origin (GH65-AC4).
font=$(curl --silent --show-error --max-time 10 --output /dev/null \
  --dump-header "$work/font-headers" --write-out '%{http_code}' "$url/fonts/Inter-Regular.ttf" || true)
font_type=$(tr -d '\r' <"$work/font-headers" 2>/dev/null | sed -n 's/^[Cc]ontent-[Tt]ype: //p')
if [ "$font" = 200 ] && [ "$font_type" = font/ttf ]; then
  check yes "the web app serves Inter as font/ttf ($font)"
else
  check no "the web app font answered $font with the type \"$font_type\""
fi

# Sign-in redirects to GitHub, or answers 503 until the owner writes
# shared/github-oauth.env (M8-AC20).
signin=$(curl --silent --show-error --max-time 10 --output /dev/null \
  --write-out '%{http_code} %{redirect_url}' "$url/auth/github/start" || true)
case $signin in
  "302 https://github.com/login/oauth/authorize?"*) check yes "sign-in redirects to GitHub (302)" ;;
  "503 "*) check yes "sign-in is not configured yet (503)" ;;
  *) check no "sign-in answered ${signin%% *}, not a redirect to GitHub or 503" ;;
esac

# Client sign-in (GH53-AC36). The metadata names this server as the issuer.
# An authorize request of an unknown client gets 400 and no redirect. A
# passkey sign-in with a made-up answer is refused; it has no Origin header,
# as a client that is not a browser has none.
meta=$(curl --silent --show-error --max-time 10 --output "$work/body" \
  --write-out '%{http_code}' "$url/.well-known/oauth-authorization-server" || true)
if [ "$meta" = 200 ] && grep -q "\"issuer\":\"$url\"" "$work/body" &&
  grep -q "\"token_endpoint\":\"$url/oauth/token\"" "$work/body"; then
  check yes "the sign-in metadata names $url as the issuer ($meta)"
elif [ "$meta" = 429 ]; then
  # The M9 failure limit of this IP answers before the server looks.
  check yes "the sign-in metadata is rate limited, so it is not checked ($meta)"
else
  check no "the sign-in metadata answered $meta, or names another issuer"
fi
authorize=$(curl --silent --show-error --max-time 10 --output /dev/null \
  --write-out '%{http_code} %{redirect_url}' \
  "$url/oauth/authorize?response_type=code&client_id=atode-smoke-unknown&redirect_uri=http%3A%2F%2F127.0.0.1%3A9%2Fcallback&state=smoke-state-0123456789&code_challenge=AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA&code_challenge_method=S256" || true)
if [ "$authorize" = "400 " ]; then
  check yes "authorize with an unknown client is refused with no redirect (400)"
elif [ "$authorize" = "429 " ]; then
  check yes "authorize is rate limited, so the refusal is not checked (429)"
else
  check no "authorize with an unknown client answered ${authorize%% *}, not 400 with no redirect"
fi
printf '%s' '{"id":"AAAAAAAAAAAAAAAAAAAAAA","clientDataJSON":"e30","authenticatorData":"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA","signature":"AAAA","userHandle":""}' >"$work/passkey"
code=$(curl --silent --show-error --max-time 10 --output "$work/body" \
  --write-out '%{http_code}' --header 'Content-Type: application/json' \
  --data "@$work/passkey" "$url/auth/passkey/sign-in" || true)
# The server answers 403 to a passkey that it does not know.
{ [ "$code" = 403 ] || refused "$code"; } && ok=yes || ok=no
check "$ok" "a passkey sign-in with a made-up answer is refused ($code)"

# Recovery by email (GH55-AC22). The address check needs a web session. A
# recovery request for an address of no account gets the same answer as
# for a real one, and sends nothing. The address is in a reserved domain.
code=$(curl --silent --show-error --max-time 10 --output "$work/body" \
  --write-out '%{http_code}' --header 'Content-Type: application/json' \
  --data '{}' "$url/auth/email/status" || true)
refused "$code" && ok=yes || ok=no
check "$ok" "the recovery email of an account needs a session ($code)"
code=$(curl --silent --show-error --max-time 10 --output "$work/body" \
  --write-out '%{http_code}' --header 'Content-Type: application/json' \
  --data '{"email":"atode-smoke@example.invalid"}' "$url/auth/email/recover" || true)
if [ "$code" = 200 ] && grep -q '^{"ok":true}$' "$work/body"; then
  check yes "a recovery request gets the one answer for every address ($code)"
elif [ "$code" = 503 ] && grep -q '"email_off"' "$work/body"; then
  check yes "recovery email is off: the owner did not write shared/email.env ($code)"
elif [ "$code" = 429 ]; then
  check yes "a recovery request is rate limited, so it is not checked ($code)"
else
  check no "a recovery request answered $code, not 200 with ok or 503 email_off"
fi

save='{"links":[{"url":"'$smoke_url'","normalizedUrl":"'$smoke_url'","title":"Atode smoke check","savedAt":"'$now'","tags":[],"favorite":false,"source":"manual"}],"method":"save"}'
code=$(call good "$save")
[ "$code" = 200 ] && grep -q "\"url\":\"$smoke_url\"" "$work/body" && ok=yes || ok=no
check "$ok" "save with the token works ($code)"

# Device sessions (GH-54). A made-up refresh token is refused. The token of
# this check is the server's own token: the server must not trade it, or
# the next smoke check would have no token. The bodies come from files, so
# no token is in an argument.
device() { # device <body file>; prints the HTTP code, body in $work/body
  curl --silent --show-error --output "$work/body" --write-out '%{http_code}' \
    --header 'Content-Type: application/json' --data "@$work/$1" \
    "$url/device" || true
}
printf '{"method":"refresh","token":"atode_rt_%s%s"}' \
  "00000000000000000000000000000000" "${unknown#atode_}" >"$work/refresh"
code=$(device refresh)
refused "$code" && ok=yes || ok=no
check "$ok" "device.refresh with an unknown refresh token is refused ($code)"
printf '{"method":"start","token":"%s"}' "$token" >"$work/start"
code=$(device start)
if [ "$code" = 400 ] && grep -q 'TokenNotTraded' "$work/body"; then
  check yes "device.start does not trade the token of this check ($code)"
elif [ "$code" = 429 ]; then
  # The M9 failure limit of this IP answers before the server looks.
  check yes "device.start is rate limited, so the trade is not checked ($code)"
else
  check no "device.start answered $code, not 400 with TokenNotTraded"
fi
rm -f "$work/start"

# Page through list until the smoke link shows or no page follows.
found=no
cursor=null
pages=0
while [ "$pages" -lt 50 ]; do
  pages=$((pages + 1))
  code=$(call good '{"cursor":'"$cursor"',"limit":500,"method":"list"}')
  [ "$code" = 200 ] || break
  if grep -q "\"url\":\"$smoke_url\"" "$work/body"; then found=yes; break; fi
  grep -q '"hasMore":true' "$work/body" || break
  cursor='"'$(sed -n 's/.*"cursor":"\([^"]*\)".*/\1/p' "$work/body")'"'
done
check "$found" "list with the token holds the saved link"

# GH31-AC11: the old name still answers API calls, and sends browser paths
# to the public URL.
if [ -n "$ATODE_LEGACY_URL" ]; then
  code=$(curl --silent --show-error --output "$work/body" --write-out '%{http_code}' \
    --header "@$work/good" --header 'Content-Type: application/json' \
    --data "$list" "$ATODE_LEGACY_URL/link" || true)
  [ "$code" = 200 ] && ok=yes || ok=no
  check "$ok" "the old name answers a token call ($code)"
  old=$(curl --silent --show-error --max-time 10 --output /dev/null \
    --write-out '%{http_code} %{redirect_url}' "$ATODE_LEGACY_URL/auth/github/start" || true)
  if [ "$old" = "308 $url/auth/github/start" ]; then
    check yes "the old name sends sign-in to $url (308)"
  else
    check no "the old name answered sign-in with ${old%% *}, not 308 to $url"
  fi
fi

# GH13-AC1, GH13-AC2: exe.dev may mark one port public, and it must be
# 8080. Every other port, the admin port 8090 too, stays behind the exe.dev
# login. A port is public when its "Mode:" line, or its own "Port:" line,
# says PUBLIC. The output goes to <evidence>/share-show-output.txt.
vm=${host%%.*}
# shellcheck disable=SC2029 # the VM name is expanded here on purpose.
if ssh exe.dev share show "$vm" >"$evidence/share-show-output.txt"; then
  public=$(awk '
    /^[[:space:]]*Port:/ { port = $2; if ($0 ~ /PUBLIC/) print port; next }
    /^[[:space:]]*Mode:/ && /PUBLIC/ && port != "" { print port }
  ' "$evidence/share-show-output.txt" | sort -u)
  only=yes
  for port in $public; do
    if [ "$port" != 8080 ]; then
      check no "share show marks port $port public"
      only=no
    fi
  done
  if ! printf '%s\n' "$public" | grep -qx 8080; then
    check no "share show does not mark port 8080 public"
  elif [ "$only" = yes ]; then
    check yes "share show marks only port 8080 public"
  fi
else
  check no "ssh exe.dev share show $vm failed"
fi

# GH13-AC3: with no exe.dev login, the admin port answers with the exe.dev
# login, not with the admin site. A request with Accept: */* gets 401 and a
# Basic challenge for the realm "exe.dev".
admin=$(curl --silent --show-error --max-time 10 --output /dev/null \
  --dump-header "$work/admin-headers" --header 'Accept: */*' \
  --write-out '%{http_code}' "https://$host:8090/" || true)
if [ "$admin" = 401 ] && tr -d '\r' <"$work/admin-headers" |
  grep -qi '^www-authenticate: basic realm="exe\.dev"'; then
  check yes "the admin port asks for the exe.dev login ($admin)"
else
  check no "the admin port answered $admin without the exe.dev login"
fi

# Remove the smoke link. The pattern holds only the fixed smoke prefix.
# shellcheck disable=SC2029 # expanded here on purpose; no secret in it.
if ssh "$host" "cd atode/current && docker compose exec -T postgres psql --username atode --dbname atode --quiet --command \"DELETE FROM link WHERE url LIKE 'https://atode-smoke.example/%'\"" >/dev/null; then
  say "INFO the smoke link is deleted from the database"
else
  say "WARN could not delete the smoke link; delete https://atode-smoke.example/ rows by hand"
fi

leaks=$(grep -rlF -- "$token" "$evidence" 2>/dev/null || true)
unset token
if [ -z "$leaks" ]; then
  check yes "no evidence file holds the token"
else
  check no "an evidence file holds the token: $(printf '%s\n' "$leaks" | sed 's|.*/||' | tr '\n' ' ' | sed 's/ $//')"
fi

if [ "$failed" -eq 0 ]; then say "Smoke check passed."; else say "Smoke check failed."; fi
exit "$failed"
