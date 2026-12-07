#!/bin/sh
# Start the local Postgres for the Atode server (development and tests).
#
# One container, atode-postgres, listens on 127.0.0.1:54390 and holds two
# databases: atode (development) and atode_test (tests). The script is safe to
# run again: it reuses a running or stopped container. It returns only when
# Postgres accepts connections. The password matches
# packages/atode_server/config/passwords.yaml and is for this local container
# only.
set -eu

name=atode-postgres
port=54390
password=atode-local-postgres
# postgres:17.12-alpine, published 2026-11-21 (outside the 7-day quarantine).
image=postgres:17.12-alpine@sha256:f9cf3e1f0066f0eb0c48707d864f0ac5941e9ff454a072077d97a4d278d07d73

if ! docker info >/dev/null 2>&1; then
  echo "Docker is not running. Start OrbStack (or another Docker engine) first." >&2
  exit 1
fi

state=$(docker inspect --format '{{.State.Status}}' "$name" 2>/dev/null || true)
case $state in
  running) ;;
  "")
    docker run --detach --name "$name" \
      --publish "127.0.0.1:$port:5432" \
      --env POSTGRES_PASSWORD="$password" \
      --env POSTGRES_DB=atode \
      --volume atode-postgres-data:/var/lib/postgresql/data \
      "$image" >/dev/null
    ;;
  *) docker start "$name" >/dev/null ;;
esac

# Wait up to 60 seconds. pg_isready over TCP, so the check also fails while
# the image's first-start script still runs on the Unix socket only.
tries=0
until docker exec "$name" pg_isready --host 127.0.0.1 --username postgres --quiet; do
  tries=$((tries + 1))
  if [ "$tries" -ge 60 ]; then
    echo "Postgres in $name did not accept connections within 60 seconds." >&2
    docker logs --tail 20 "$name" >&2
    exit 1
  fi
  sleep 1
done

exists=$(docker exec "$name" psql --username postgres --dbname postgres --tuples-only --no-align \
  --command "SELECT 1 FROM pg_database WHERE datname = 'atode_test'")
if [ "$exists" != "1" ]; then
  docker exec "$name" createdb --username postgres atode_test
fi

echo "Postgres is ready on 127.0.0.1:$port (databases atode and atode_test)."
