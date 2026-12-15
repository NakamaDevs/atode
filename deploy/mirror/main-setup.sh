#!/bin/sh
# Prepare the main Postgres for a mirror (GH86-AC5, GH86-AC6).
#
# Runs in the main Postgres container. On the main host:
#
#   ATODE_REPLICA_PASSWORD=<password> docker compose exec -T \
#     -e ATODE_REPLICA_PASSWORD postgres sh -s -- <mirror address> \
#     < deploy/mirror/main-setup.sh
#
# <mirror address> is the one Tailscale address of the mirror host. The
# script makes the role atode_replica (LOGIN REPLICATION only), the
# physical slot atode_mirror, sets max_slot_wal_keep_size (4GB, or
# ATODE_MIRROR_WAL_KEEP), adds one pg_hba.conf line for that address, and
# reloads the configuration. A second run changes nothing. psql reads the
# password from the environment, so it is never in a command line or in
# the output.
set -eu

fail() {
  echo "main-setup.sh: $*" >&2
  exit 2
}

ipv4() {
  case $1 in *[!0-9.]* | .* | *. | *..* | 0.0.0.0) return 1 ;; esac
  old_ifs=$IFS
  IFS=.
  # shellcheck disable=SC2086 # Split the address on dots on purpose.
  set -- $1
  IFS=$old_ifs
  [ $# -eq 4 ] || return 1
  for part in "$@"; do
    [ "${#part}" -le 3 ] && [ "$part" -le 255 ] || return 1
  done
}

ipv6() {
  case $1 in *[!0-9a-fA-F:]* | :: | *:::*) return 1 ;; *:*:*) return 0 ;; *) return 1 ;; esac
}

address=${1:-}
if ipv4 "$address"; then
  prefix=32
elif ipv6 "$address"; then
  prefix=128
else
  fail "give the one Tailscale address of the mirror, not \"$address\"."
fi
keep=${ATODE_MIRROR_WAL_KEEP:-4GB}
case $keep in
  *[!0-9A-Z]* | [!0-9]*) fail "ATODE_MIRROR_WAL_KEEP must look like 4GB, not \"$keep\"." ;;
  *MB | *GB | *TB) ;;
  *) fail "ATODE_MIRROR_WAL_KEEP must look like 4GB, not \"$keep\"." ;;
esac
[ -n "${ATODE_REPLICA_PASSWORD:-}" ] || fail "set ATODE_REPLICA_PASSWORD to the replication password."
: "${PGDATA:?PGDATA is not set}"
user=${POSTGRES_USER:-atode}
database=${POSTGRES_DB:-atode}

line="host replication atode_replica $address/$prefix scram-sha-256"
hba=$PGDATA/pg_hba.conf
if ! grep -qxF "$line" "$hba"; then
  printf '%s\n' "$line" >>"$hba"
fi

psql -v ON_ERROR_STOP=1 --no-psqlrc --quiet --output /dev/null --username "$user" --dbname "$database" <<SQL
\\getenv replica_password ATODE_REPLICA_PASSWORD
SELECT format('CREATE ROLE atode_replica WITH LOGIN REPLICATION NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT PASSWORD %L', :'replica_password')
  WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'atode_replica') \\gexec
SELECT format('ALTER ROLE atode_replica WITH LOGIN REPLICATION NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT PASSWORD %L', :'replica_password') \\gexec
SELECT pg_create_physical_replication_slot('atode_mirror')
  WHERE NOT EXISTS (SELECT 1 FROM pg_replication_slots WHERE slot_name = 'atode_mirror');
ALTER SYSTEM SET max_slot_wal_keep_size = '$keep';
SELECT pg_reload_conf();
SQL
echo "The main Postgres takes replication from $address/$prefix with the slot atode_mirror."
