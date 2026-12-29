#!/bin/sh
# Smoke-check the deployed Atode server (M7-AC9, M7-AC10, M8-AC20,
# GH13-AC1 to GH13-AC3, GH53-AC36).
#
# Calls the public API: `list` with no token, a wrong token, and an unknown
# atode_ token must be refused (401); /auth/github/start must redirect to
# GitHub, or answer 503 before the OAuth App exists; `save` with the token
# (the migrated client's) and `list` must work, and `search` must then find
# the saved link. The token comes over ssh into a variable and a mode-600
# header file, and is never printed.
#
# The token is the one of the "Migrated client" of the owner's account. So
# the smoke link (https://atode-smoke.example/<time>) is deleted through
# link.update with a tombstone right after search reads it back (GH-64). The
# change feed gives the tombstone to each app that synced the link. An exit
# trap sends the tombstone when the script stops after the save, and each
# run first deletes the smoke links that a killed run left. The script never
# deletes a row with SQL.
#
# It checks that `share show` of exe.dev marks only port 8080 public. It
# asks the exe.dev HTTPS API with a key from Keychain that may run only
# `share show`, so the check does not need the SSH key in 1Password. With no
# key, or when exe.dev refuses it, it uses `ssh exe.dev` (#104).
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
# The build that each feed call sends. A server with a minimum client
# version refuses a feed call with no build (GH77-AC28).
build=smoke/1.0.0
host=$ATODE_DEPLOY_HOST
evidence=${ATODE_EVIDENCE_DIR:-build/evidence}
mkdir -p "$evidence"
out=$evidence/smoke-output.txt
work=$(mktemp -d)
: >"$out"
failed=0
# The smoke link of this run: "saved" after the save call, "deleted" after
# its tombstone.
smoke_link=none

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

# smoke_links: prints the url of each live smoke link. link.search gives only
# the links that match, so it works for an account of any size (GH64-AC7). It
# fails when an answer is wrong, or when a page follows the last page that it
# may read: then nobody knows which links the rest holds.
smoke_links() {
  cursor=
  pages=0
  while [ "$pages" -lt 50 ]; do
    pages=$((pages + 1))
    code=$(call good '{"build":"'"$build"'","query":"https://atode-smoke.example/","limit":100,"method":"search"'"$cursor"'}')
    [ "$code" = 200 ] && grep -q '"states":\[' "$work/body" || return 1
    grep -o '"url":"https://atode-smoke\.example/[0-9TZ]*"' "$work/body" |
      sed 's/^"url":"//; s/"$//' || true
    next=$(sed -n 's/.*"cursor":"\([^"]*\)".*/\1/p' "$work/body")
    [ -n "$next" ] || return 0
    cursor=',"cursor":"'$next'"'
  done
  return 1
}

# tombstone <url>...: sends one link.update with a tombstone of each url and
# prints the HTTP code. The answer is in $work/body. The merge rule of M11
# keeps the first save and the later deletedAt, and a delete beats every
# change, so the stored link becomes a tombstone.
tombstone() {
  when=$(date -u +%Y-%m-%dT%H:%M:%S.000Z)
  states=
  for link in "$@"; do
    states="$states${states:+,}"'{"link":{"url":"'$link'","normalizedUrl":"'$link'","title":"Atode smoke check","savedAt":"'$when'","tags":[],"favorite":false,"source":"manual"},"readChangedAt":"'$when'","archivedChangedAt":"'$when'","tagsChangedAt":"'$when'","favoriteChangedAt":"'$when'","deletedAt":"'$when'"}'
  done
  call good '{"states":['"$states"'],"method":"update"}'
}

# delete_smoke_link: sends the tombstone of the smoke link of this run, once.
delete_smoke_link() {
  [ "$smoke_link" = saved ] || return 0
  smoke_link=deleted
  code=$(tombstone "$smoke_url")
  # The call holds one state, so the answer holds one state. The server
  # leaves out a deletedAt that is null.
  if [ "$code" = 200 ] && grep -qF "\"url\":\"$smoke_url\"" "$work/body" &&
    grep -q '"deletedAt":"' "$work/body"; then
    check yes "the smoke link is deleted with a tombstone ($code)"
  else
    check no "the tombstone of $smoke_url answered $code; the next smoke run deletes it"
  fi
}

# GH64-AC2: a run that stops after the save still sends the tombstone.
# shellcheck disable=SC2329 # the EXIT trap below calls it.
finish() {
  delete_smoke_link || true
  rm -rf "$work"
}
trap finish EXIT
trap 'exit 1' HUP INT TERM

say "Atode smoke check of $url, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
list='{"build":"'"$build"'","cursor":null,"limit":500,"method":"list"}'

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

# The iOS app (GH22-AC17): the Apple file names it, an app-bound challenge
# works, and a made-up answer for the app is refused. The challenge row
# expires by itself.
apple=$(curl --silent --show-error --max-time 10 --output "$work/body" \
  --write-out '%{http_code} %{content_type}' \
  "$url/.well-known/apple-app-site-association" || true)
# The server can add parameters such as "; charset=utf-8" to the type.
case "$apple" in
"200 application/json" | "200 application/json;"*) apple_ok=yes ;;
*) apple_ok=no ;;
esac
if [ "$apple_ok" = yes ] &&
  grep -q '"webcredentials":{"apps":\["SZP43QR59Q.com.nakamadevs.atode"' "$work/body"; then
  check yes "the Apple file names the iOS app for passkeys ($apple)"
else
  check no "the Apple file answered $apple, or does not name SZP43QR59Q.com.nakamadevs.atode"
fi
# The hand-off redirect of the iOS app (GH22-AC10, AC9).
if [ "$apple_ok" = yes ] &&
  grep -q '"components":\[{"/":"/app/oauth/ios"}\]' "$work/body"; then
  check yes "the Apple file gives /app/oauth/ios to the iOS app"
else
  check no "the Apple file gives no /app/oauth/ios to the iOS app"
fi
code=$(curl --silent --show-error --max-time 10 --output "$work/body" \
  --write-out '%{http_code}' "$url/app/oauth/ios?code=smoke-code&state=smoke-state" || true)
if [ "$code" = 200 ] && grep -q 'Go back to the Atode app' "$work/body" &&
  ! grep -q 'smoke-code\|smoke-state\|code=' "$work/body"; then
  check yes "the iOS sign-in page says to go back to the app ($code)"
else
  check no "the iOS sign-in page answered $code, or shows the code"
fi
printf '%s' '{"purpose":"sign-in","client_id":"atode-ios"}' >"$work/options"
code=$(curl --silent --show-error --max-time 10 --output "$work/body" \
  --write-out '%{http_code}' --header 'Content-Type: application/json' \
  --data "@$work/options" "$url/auth/passkey/options" || true)
if [ "$code" = 200 ] && grep -q '"challenge":"' "$work/body"; then
  check yes "the iOS app gets a passkey challenge ($code)"
elif [ "$code" = 429 ]; then
  check yes "the passkey options are rate limited, so they are not checked ($code)"
else
  check no "the iOS app gets no passkey challenge ($code)"
fi
printf '%s' '{"id":"AAAAAAAAAAAAAAAAAAAAAA","clientDataJSON":"e30","authenticatorData":"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA","signature":"AAAA","userHandle":"","client_id":"atode-ios","label":"Smoke"}' >"$work/passkey"
code=$(curl --silent --show-error --max-time 10 --output "$work/body" \
  --write-out '%{http_code}' --header 'Content-Type: application/json' \
  --data "@$work/passkey" "$url/auth/passkey/sign-in" || true)
{ [ "$code" = 403 ] || refused "$code"; } && ok=yes || ok=no
check "$ok" "an iOS passkey sign-in with a made-up answer is refused ($code)"

# The Android app (GH22-AC17): the Play certificates and no other, the
# page of the hand-off redirect, and the app-bound passkey routes.
links=$(curl --silent --show-error --max-time 10 --output "$work/body" \
  --write-out '%{http_code} %{content_type}' \
  "$url/.well-known/assetlinks.json" || true)
prints='"E4:68:B0:D2:0C:50:92:F5:8D:0F:12:E3:AF:1F:4E:0B:F5:E4:05:C7:DA:62:99:82:ED:4C:19:10:7B:B2:45:46","18:09:68:8F:88:17:91:4C:4B:8F:CA:83:08:47:BD:1C:22:82:81:59:F4:5E:00:1A:B8:BE:4D:C5:48:7F:DB:4E","2C:13:2A:BE:A7:AC:49:C6:D5:1F:B8:99:F2:20:FD:FA:FB:8F:99:D0:C3:D4:15:07:27:F6:F4:E0:4F:0F:23:79"'
case "$links" in
"200 application/json" | "200 application/json;"*) links_ok=yes ;;
*) links_ok=no ;;
esac
if [ "$links_ok" = yes ] &&
  grep -qF "\"package_name\":\"com.nakamadevs.atode\",\"sha256_cert_fingerprints\":[$prints]" "$work/body"; then
  check yes "the Android file names the app with the Play certificates only ($links)"
else
  check no "the Android file does not name the app with the Play certificates only ($links)"
fi
code=$(curl --silent --show-error --max-time 10 --output "$work/body" \
  --write-out '%{http_code}' "$url/app/oauth/android?code=smoke-code&state=smoke-state" || true)
if [ "$code" = 200 ] && grep -q 'Go back to the Atode app' "$work/body" &&
  ! grep -q 'smoke-code\|smoke-state\|code=' "$work/body"; then
  check yes "the Android sign-in page says to go back to the app ($code)"
else
  check no "the Android sign-in page answered $code, or shows the code"
fi
printf '%s' '{"purpose":"sign-in","client_id":"atode-android"}' >"$work/options"
code=$(curl --silent --show-error --max-time 10 --output "$work/body" \
  --write-out '%{http_code}' --header 'Content-Type: application/json' \
  --data "@$work/options" "$url/auth/passkey/options" || true)
if [ "$code" = 200 ] && grep -q '"challenge":"' "$work/body"; then
  check yes "the Android app gets a passkey challenge ($code)"
elif [ "$code" = 429 ]; then
  check yes "the passkey options are rate limited, so they are not checked ($code)"
else
  check no "the Android app gets no passkey challenge ($code)"
fi
printf '%s' '{"id":"AAAAAAAAAAAAAAAAAAAAAA","clientDataJSON":"e30","authenticatorData":"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA","signature":"AAAA","userHandle":"","client_id":"atode-android","label":"Smoke"}' >"$work/passkey"
code=$(curl --silent --show-error --max-time 10 --output "$work/body" \
  --write-out '%{http_code}' --header 'Content-Type: application/json' \
  --data "@$work/passkey" "$url/auth/passkey/sign-in" || true)
{ [ "$code" = 403 ] || refused "$code"; } && ok=yes || ok=no
check "$ok" "an Android passkey sign-in with a made-up answer is refused ($code)"

# The remote MCP endpoint (GH51-AC25). The metadata names this server, and
# a call with no token gets 401 with the URL of that metadata. The call
# reaches no tool and stores nothing.
mcp_meta="$url/.well-known/oauth-protected-resource/mcp"
code=$(curl --silent --show-error --max-time 10 --output "$work/body" \
  --write-out '%{http_code}' "$mcp_meta" || true)
if [ "$code" = 200 ] && grep -q "\"resource\":\"$url/mcp\"" "$work/body" &&
  grep -q "\"authorization_servers\":\[\"$url\"\]" "$work/body"; then
  check yes "the MCP metadata names $url/mcp as the resource ($code)"
elif [ "$code" = 429 ]; then
  check yes "the MCP metadata is rate limited, so it is not checked ($code)"
else
  check no "the MCP metadata answered $code, or names another resource"
fi
code=$(curl --silent --show-error --max-time 10 --output /dev/null \
  --dump-header "$work/mcp-headers" --write-out '%{http_code}' \
  --header 'Content-Type: application/json' --data '{}' "$url/mcp" || true)
if [ "$code" = 401 ] &&
  tr -d '\r' <"$work/mcp-headers" |
  grep -qi "^www-authenticate: Bearer resource_metadata=\"$mcp_meta\""; then
  check yes "the MCP endpoint with no token is refused and names its metadata ($code)"
elif [ "$code" = 429 ]; then
  check yes "the MCP endpoint is rate limited, so the refusal is not checked ($code)"
else
  check no "the MCP endpoint with no token answered $code, or names no metadata"
fi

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

# GH64-AC3: delete the smoke links that a killed run left.
if ! earlier=$(smoke_links); then
  check no "the search for smoke links of earlier runs did not read every page"
elif [ -n "$earlier" ]; then
  # shellcheck disable=SC2086 # one argument for each url; a url has no space.
  count=$(printf '%s\n' $earlier | wc -l | tr -d ' ')
  # shellcheck disable=SC2086
  code=$(tombstone $earlier)
  if [ "$code" = 200 ]; then
    if [ "$count" = 1 ]; then
      say "INFO 1 smoke link of an earlier run is deleted with a tombstone"
    else
      say "INFO $count smoke links of earlier runs are deleted with a tombstone"
    fi
  else
    check no "the tombstone of $count smoke links of earlier runs answered $code"
  fi
fi

save='{"links":[{"url":"'$smoke_url'","normalizedUrl":"'$smoke_url'","title":"Atode smoke check","savedAt":"'$now'","tags":[],"favorite":false,"source":"manual"}],"method":"save"}'
smoke_link=saved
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

code=$(call good "$list")
[ "$code" = 200 ] && grep -q '"links":\[' "$work/body" && ok=yes || ok=no
check "$ok" "list with the token works ($code)"

found=no
smoke_links >"$work/links" && grep -qxF "$smoke_url" "$work/links" && found=yes
check "$found" "search with the token finds the saved link"

# GH64-AC1: delete the smoke link now, so it is live for a few seconds only.
delete_smoke_link
# "Gone" proves something only when the same search found the link before,
# and when it read every page now (GH64-AC7).
gone=no
smoke_links >"$work/links" && ! grep -qxF "$smoke_url" "$work/links" && gone=$found
check "$gone" "search no longer finds the smoke link"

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
# says PUBLIC. The API answers in JSON: "port" and "status":"public". The
# output goes to <evidence>/share-show-output.txt.
vm=${host%%.*}
share=$evidence/share-show-output.txt

share_from_api() { # writes the JSON answer to $share; the key stays in $work
  security find-generic-password -a atode -s atode-exe-dev-share-show -w \
    >"$work/exe-key" 2>/dev/null || return 1
  sed 's/^/Authorization: Bearer /' "$work/exe-key" >"$work/exe-auth"
  code=$(curl --silent --show-error --max-time 20 --output "$share" \
    --write-out '%{http_code}' --header "@$work/exe-auth" \
    --data "share show $vm" https://exe.dev/exec || true)
  [ "$code" = 200 ] && return 0
  say "INFO the exe.dev API answered $code; the check uses ssh exe.dev"
  return 1
}

# shellcheck disable=SC2029 # the VM name is expanded here on purpose.
if share_from_api || ssh exe.dev share show "$vm" >"$share"; then
  public=$(awk '
    /^[[:space:]]*Port:/ { port = $2; if ($0 ~ /PUBLIC/) print port; next }
    /^[[:space:]]*Mode:/ && /PUBLIC/ && port != "" { print port }
  ' "$share" | sort -u)
  if grep -q '"status":"public"' "$share"; then
    public=$(grep -o '"port":[0-9]*' "$share" | cut -d: -f2 | sort -u)
  fi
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

leaks=$(grep -rlF -- "$token" "$evidence" 2>/dev/null || true)
unset token
if [ -z "$leaks" ]; then
  check yes "no evidence file holds the token"
else
  check no "an evidence file holds the token: $(printf '%s\n' "$leaks" | sed 's|.*/||' | tr '\n' ' ' | sed 's/ $//')"
fi

if [ "$failed" -eq 0 ]; then say "Smoke check passed."; else say "Smoke check failed."; fi
exit "$failed"
