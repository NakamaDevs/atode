#!/bin/sh
# Promote the mirror Postgres to the main database (GH86-AC10, GH86-AC11).
#
# Runs in the mirror Postgres container. On the mirror host:
#
#   docker compose exec -T postgres sh -s < deploy/mirror/promote.sh
#
# 1. It refuses while the main Postgres answers over the private link, so
#    the two copies never both take writes. Exit code 3.
# 2. It waits until the standby has replayed all WAL that it received,
#    for at most 60 seconds. Exit code 4.
# 3. It runs pg_promote() and waits until the database leaves recovery.
#    The Atode server of the mirror then starts as a main server by
#    itself (GH86-AC3).
set -eu

fail() {
  echo "promote.sh: $1" >&2
  exit "${2:-2}"
}

[ -n "${ATODE_MIRROR_MAIN_HOST:-}" ] || fail "ATODE_MIRROR_MAIN_HOST is not set."
port=${ATODE_MIRROR_MAIN_PORT:-5432}
pause=${ATODE_PROMOTE_CHECK_SECONDS:-5}
replay_limit=${ATODE_PROMOTE_REPLAY_SECONDS:-60}
user=${POSTGRES_USER:-atode}
database=${POSTGRES_DB:-atode}

query() {
  psql --no-psqlrc --quiet --tuples-only --no-align \
    --username "$user" --dbname "$database" --command "$1" </dev/null
}

if [ "$(query 'SELECT pg_is_in_recovery()')" = f ]; then
  echo "The database is already promoted. Nothing to do."
  exit 0
fi

# 1. The fence check: 3 checks, $pause seconds apart. pg_isready exits 0
# when the server accepts connections and 1 when it rejects them; both
# mean that the main Postgres is there.
check=1
while [ "$check" -le 3 ]; do
  status=0
  pg_isready --host "$ATODE_MIRROR_MAIN_HOST" --port "$port" --timeout 3 >/dev/null 2>&1 || status=$?
  if [ "$status" -le 1 ]; then
    fail "the main Postgres at $ATODE_MIRROR_MAIN_HOST:$port still answers. Stop the main server first. On the main host: docker compose stop server postgres. Then run promote.sh again." 3
  fi
  [ "$check" -lt 3 ] && sleep "$pause"
  check=$((check + 1))
done
echo "The main Postgres does not answer after 3 checks."

# 2. Apply what the standby received.
waited=0
until [ "$(query 'SELECT pg_last_wal_receive_lsn() IS NULL OR pg_last_wal_receive_lsn() <= pg_last_wal_replay_lsn()')" = t ]; do
  [ "$waited" -ge "$replay_limit" ] && fail "the standby did not replay the received WAL in $replay_limit seconds. Nothing is promoted." 4
  sleep 1
  waited=$((waited + 1))
done
last=$(query 'SELECT pg_last_xact_replay_timestamp()')

# 3. Promote.
[ "$(query 'SELECT pg_promote(true, 60)')" = t ] || fail "pg_promote did not finish in 60 seconds." 5
waited=0
until [ "$(query 'SELECT pg_is_in_recovery()')" = f ]; do
  [ "$waited" -ge 60 ] && fail "the database is still in recovery after pg_promote." 5
  sleep 1
  waited=$((waited + 1))
done

echo "Promoted. The last replayed commit of the main server is from ${last:-no commit}."
echo "The mirror server starts as the main server in about 10 seconds."
echo "Check it: curl https://<public host>/mirror/status shows \"role\":\"main\"."
echo "Next, the owner step: point the DNS name of the server at this host."
