#!/bin/sh
# Start the mirror Postgres as a standby of the main Postgres (GH86-AC8).
#
# The entry point of the postgres service of deploy/mirror/compose.yaml.
# With an empty data volume, it copies the main database with
# pg_basebackup over the private link, with the slot atode_mirror, and
# writes the standby settings. Then it starts Postgres with the entry point
# of the image, which sees the data and starts a hot standby. With data in
# the volume, it starts at once. A failed copy stops the container, and the
# restart policy tries again.
#
# pg_basebackup gets the password from PGPASSWORD, so it is not in a
# command line. --write-recovery-conf stores it in postgresql.auto.conf in
# the data volume, because the standby needs it to connect again.
set -eu

fail() {
  echo "standby-entrypoint.sh: $*" >&2
  exit 2
}

[ -n "${ATODE_MIRROR_MAIN_HOST:-}" ] || fail "ATODE_MIRROR_MAIN_HOST is not set."
[ -n "${ATODE_REPLICA_PASSWORD:-}" ] || fail "ATODE_REPLICA_PASSWORD is not set."
data=${PGDATA:-/var/lib/postgresql/data}
port=${ATODE_MIRROR_MAIN_PORT:-5432}
entrypoint=${ATODE_POSTGRES_ENTRYPOINT:-/usr/bin/docker-entrypoint.sh}

if [ ! -s "$data/PG_VERSION" ]; then
  echo "standby: copying the main database from $ATODE_MIRROR_MAIN_HOST:$port."
  mkdir -p "$data"
  as_postgres=
  if [ "$(id -u)" = 0 ]; then
    chown postgres:postgres "$data"
    chmod 700 "$data"
    as_postgres="gosu postgres"
  fi
  # shellcheck disable=SC2086 # as_postgres is empty or two words.
  if ! PGPASSWORD=$ATODE_REPLICA_PASSWORD $as_postgres pg_basebackup \
    --host "$ATODE_MIRROR_MAIN_HOST" --port "$port" --username atode_replica \
    --pgdata "$data" --slot atode_mirror --write-recovery-conf \
    --wal-method stream --checkpoint fast --no-password; then
    echo "standby: the copy failed. The container stops and tries again." >&2
    exit 1
  fi
  echo "standby: the copy is done."
fi
exec "$entrypoint" postgres
