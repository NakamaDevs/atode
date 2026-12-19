#!/bin/sh
# Back up the Atode Postgres database on the exe.dev VM (M7-AC6).
#
# Usage: backup.sh nightly | before-<release>
#
# Runs from a release directory (the systemd timer uses current/). Writes a
# compressed custom-format pg_dump to shared/backups/<name>.dump with mode
# 600. Restore one with pg_restore. pg_dump runs with no pipe, so a failed
# dump fails the script and leaves no file. "nightly" names the file by the
# UTC date. After a good dump, it keeps the 7 newest nightly dumps of the last
# 7 days, and deletes each before-<release> dump that is 28 days old
# (GH105-AC13). A failed dump deletes nothing (GH105-AC14).
set -eu
umask 077

root=${ATODE_ROOT:-/home/exedev/atode}
backups=$root/shared/backups

case ${1:-} in
  nightly) name=nightly-$(date -u +%Y-%m-%d) ;;
  before-[0-9]*)
    case $1 in *[!0-9a-z.-]*) echo "backup.sh: invalid name $1" >&2; exit 2 ;; esac
    name=$1
    ;;
  *) echo "Usage: backup.sh nightly | before-<release>" >&2; exit 2 ;;
esac

mkdir -p "$backups"
chmod 700 "$backups"
out=$backups/$name.dump
partial=$out.partial
if ! docker compose exec -T postgres \
  pg_dump --username atode --dbname atode --format custom --compress 6 >"$partial"; then
  rm -f "$partial"
  echo "backup.sh: pg_dump failed; no backup written." >&2
  exit 1
fi
chmod 600 "$partial"
mv "$partial" "$out"

if [ "$1" = nightly ]; then
  # Names hold only [a-z0-9.-], so ls output is safe to read line by line.
  # shellcheck disable=SC2012
  ls -1t "$backups"/nightly-*.dump | tail -n +8 | while IFS= read -r old; do
    rm -f "$old"
  done
  # The data of a deleted account must leave the dumps too (GH105-AC13).
  # The new dump is complete here, so a backup always stays. find counts
  # full days: +27 is 28 days or more. The timer runs once a day, so a
  # release dump goes before it is 30 days old, also after one missed run.
  find "$backups" -maxdepth 1 -type f -name 'nightly-*.dump' -mtime +6 -exec rm -f {} +
  find "$backups" -maxdepth 1 -type f -name 'before-*.dump' -mtime +27 -exec rm -f {} +
  find "$backups" -maxdepth 1 -type f -name '*.dump.partial' -mtime +0 -exec rm -f {} +
fi
echo "Backup written: $out"
