#!/bin/sh
# Runs on the VM: point current at an older release and start it (issue #15,
# REL-AC15). scripts/rollback.sh sends this file over ssh with
# `sh -s -- <release>`, so it also works for releases older than this file.
#
# It waits until `list` answers on 127.0.0.1:8080, like install-exe.sh. When
# the release does not answer, it points current back at the release that
# ran before and starts that again. It does not touch the database.
#
# ATODE_ROOT and ATODE_WAIT_SECONDS exist for the tests.
set -eu

root=${ATODE_ROOT:-/home/exedev/atode}
wait_seconds=${ATODE_WAIT_SECONDS:-120}
release=${1:-}

fail() {
  echo "rollback-exe.sh: $*" >&2
  exit 1
}

case $release in
  '' | *[!0-9a-f.-]*) fail "'$release' is not a release name." ;;
esac
target=$root/releases/$release
[ -d "$target" ] || fail "release $release is not in $root/releases."
previous=$(readlink "$root/current" 2>/dev/null || true)
[ "$previous" != "$target" ] || fail "release $release is the current release already."

api_answers() {
  started=$(date +%s)
  while [ $(($(date +%s) - started)) -lt "$wait_seconds" ]; do
    code=$(curl --silent --max-time 5 --output /dev/null --write-out '%{http_code}' \
      --header "@$root/shared/smoke-header" --header 'Content-Type: application/json' \
      --data '{"cursor":null,"limit":1,"method":"list"}' \
      http://127.0.0.1:8080/link || true)
    [ "$code" = 200 ] && return 0
    sleep 1
  done
  return 1
}

start_release() {
  ln -sfn "$1" "$root/current"
  (cd "$root/current" && docker compose up --detach --remove-orphans) && api_answers
}

if start_release "$target"; then
  echo "Release $release runs and its API answers."
  exit 0
fi
if [ -n "$previous" ] && start_release "$previous"; then
  fail "release $release did not start or its API did not answer. Current is back at ${previous##*/}."
fi
fail "release $release did not start, and ${previous##*/} did not start again. Check docker compose logs."
