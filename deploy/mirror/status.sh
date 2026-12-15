#!/bin/sh
# Print the state of the mirror Postgres and its delay (GH-86).
#
#   docker compose exec -T postgres sh -s < deploy/mirror/status.sh
set -eu
psql --no-psqlrc --quiet --username "${POSTGRES_USER:-atode}" --dbname "${POSTGRES_DB:-atode}" \
  --expanded --command "SELECT pg_is_in_recovery() AS standby,
    (SELECT status FROM pg_stat_wal_receiver LIMIT 1) AS receiver,
    pg_last_xact_replay_timestamp() AS last_replayed_commit,
    now() - pg_last_xact_replay_timestamp() AS replay_delay,
    pg_wal_lsn_diff(pg_last_wal_receive_lsn(), pg_last_wal_replay_lsn()) AS unapplied_bytes" </dev/null
