#!/bin/sh
# Install one Atode server release on the exe.dev VM (M7-AC4, AC5, AC6).
#
# scripts/deploy.sh uploads a release to $ATODE_ROOT/incoming/<release>/ and
# runs this script there. The script:
#
# 1. creates shared/ (mode 700), and on the first install generates the API
#    token and the database password (mode 600) and copies owner.env to
#    shared/access.env (M8). It never prints them;
# 2. copies the release to releases/<release>/ and loads its image, and
#    refuses an image whose ID is not the one in release.env;
# 3. backs up the running database to shared/backups/before-<release>.dump;
# 4. installs the nightly backup timer;
# 5. points current at the release, starts it with Docker Compose, and waits
#    until the API answers. When that fails, it restores the database from
#    the step 3 backup, because the new release can have migrated it, then
#    points current back at the previous release and starts that again.
#
# When the install fails, the new release directory is removed unless current
# points at it, so the same release can be deployed again.
#
# ATODE_ROOT, ATODE_SYSTEMD_DIR, and ATODE_WAIT_SECONDS exist for the tests.
set -eu
umask 077

root=${ATODE_ROOT:-/home/exedev/atode}
units=${ATODE_SYSTEMD_DIR:-/etc/systemd/system}
wait_seconds=${ATODE_WAIT_SECONDS:-120}
incoming=$(pwd -P)
shared=$root/shared

fail() {
  echo "install-exe.sh: $*" >&2
  exit 1
}

# release.env holds three plain assignments. Read them without running it.
value() {
  sed -n "s/^$1=\\(.*\\)\$/\\1/p" "$incoming/release.env" | head -n 1
}
release=$(value ATODE_RELEASE)
image=$(value ATODE_IMAGE)
image_id=$(value ATODE_IMAGE_ID)
case $release in
  [0-9]*.[0-9]*.[0-9]*-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]) ;;
  *) fail "release.env has no valid ATODE_RELEASE." ;;
esac
case $release in *[!0-9a-f.-]*) fail "release.env has no valid ATODE_RELEASE." ;; esac
[ "$image" = "atode-server:$release" ] || fail "release.env has no valid ATODE_IMAGE."
case $image_id in
  sha256:*) [ "${#image_id}" -eq 71 ] || fail "release.env has no valid ATODE_IMAGE_ID." ;;
  *) fail "release.env has no valid ATODE_IMAGE_ID." ;;
esac

target=$root/releases/$release
if [ -e "$target" ]; then
  [ "$(readlink "$root/current" 2>/dev/null || true)" != "$target" ] ||
    fail "release $release is the current release. Deploy a new commit or version."
  # A directory left by an install that was cut off. Nothing runs from it.
  rm -rf "$target"
fi

# The main Postgres port for a mirror, only when the owner writes
# shared/replication.env (GH86-AC7). The value is one IPv4 address: the
# Tailscale address of this host.
replication_bind=
if [ -e "$shared/replication.env" ]; then
  replication_bind=$(sed -n 's/^ATODE_REPLICATION_BIND=\(.*\)$/\1/p' "$shared/replication.env" | head -n 1)
  bad_bind() { fail "shared/replication.env has no valid ATODE_REPLICATION_BIND (one IPv4 address)."; }
  case $replication_bind in '' | *[!0-9.]* | .* | *. | *..* | 0.0.0.0) bad_bind ;; esac
  # shellcheck disable=SC2086 # Split the address on dots on purpose.
  parts=$(IFS=.; set -- $replication_bind; echo $#)
  [ "$parts" -eq 4 ] || bad_bind
fi

# 1. Secrets. Each one is made once and kept across releases.
mkdir -p "$root/releases" "$shared/backups"
chmod 700 "$shared" "$shared/backups"
for name in api-token db-password; do
  if [ ! -s "$shared/$name" ]; then
    openssl rand -hex 32 >"$shared/$name.new"
    mv "$shared/$name.new" "$shared/$name"
  fi
  chmod 600 "$shared/$name"
done
token=$(cat "$shared/api-token")
db_password=$(cat "$shared/db-password")
printf 'POSTGRES_PASSWORD=%s\n' "$db_password" >"$shared/postgres.env.new"
printf 'SERVERPOD_DATABASE_PASSWORD=%s\nSERVERPOD_PASSWORD_atodeApiToken=%s\n' \
  "$db_password" "$token" >"$shared/server.env.new"
# curl reads the header from this file, so the token is not in its arguments.
printf 'Authorization: Bearer %s\n' "$token" >"$shared/smoke-header"
unset token db_password
for name in postgres.env server.env; do
  chmod 600 "$shared/$name.new"
  mv "$shared/$name.new" "$shared/$name"
done
chmod 600 "$shared/smoke-header"

# The owner and the allowlist (M8). Written once from the release's
# owner.env; the owner edits shared/access.env later. The OAuth App file is
# the owner's; the install only keeps it private.
if [ ! -s "$shared/access.env" ]; then
  [ -s "$incoming/owner.env" ] || fail "the release has no owner.env."
  cp "$incoming/owner.env" "$shared/access.env.new"
  chmod 600 "$shared/access.env.new"
  mv "$shared/access.env.new" "$shared/access.env"
fi
chmod 600 "$shared/access.env"
if [ -e "$shared/github-oauth.env" ]; then
  chmod 600 "$shared/github-oauth.env"
fi
# The email sender file is the owner's too (#55). It holds an API token.
if [ -e "$shared/email.env" ]; then
  chmod 600 "$shared/email.env"
fi

# 2. The release and its image. From here on, a failed install removes the
# new release directory, unless current points at it.
installed=no
cleanup() {
  if [ "$installed" != yes ] && [ "$(readlink "$root/current" 2>/dev/null || true)" != "$target" ]; then
    rm -rf "$target"
  fi
}
trap cleanup EXIT
mkdir "$target"
cp -R "$incoming/." "$target/"
if [ -n "$replication_bind" ]; then
  printf 'COMPOSE_FILE=compose.yaml:compose.replication.yaml\nATODE_REPLICATION_BIND=%s\n' \
    "$replication_bind" >>"$target/.env"
fi
docker load --input "$target/image.tar.gz" >/dev/null
loaded=$(docker image inspect --format '{{.Id}}' "$image")
[ "$loaded" = "$image_id" ] || fail "the loaded image ID $loaded is not $image_id from release.env."

# 3. Back up the running database before a new release migrates it.
previous=$(readlink "$root/current" 2>/dev/null || true)
backup=
if [ -n "$previous" ] && [ -n "$(cd "$previous" && docker compose ps --status running --quiet postgres)" ]; then
  (cd "$previous" && sh ./backup.sh "before-$release")
  backup=$shared/backups/before-$release.dump
fi

# 4. The nightly backup timer. It runs current/backup.sh, so it can be
# installed before the switch.
sudo tee "$units/atode-backup.service" >/dev/null <<EOF
[Unit]
Description=Atode nightly Postgres backup
After=docker.service

[Service]
Type=oneshot
User=exedev
WorkingDirectory=$root/current
ExecStart=/bin/sh $root/current/backup.sh nightly
EOF
sudo tee "$units/atode-backup.timer" >/dev/null <<EOF
[Unit]
Description=Atode nightly Postgres backup

[Timer]
OnCalendar=*-*-* 03:30:00 UTC
Persistent=true
RandomizedDelaySec=10m

[Install]
WantedBy=timers.target
EOF
sudo systemctl daemon-reload
sudo systemctl enable --now atode-backup.timer

# 5. Switch, start, and check. Each probe has a time limit, and the wait
# counts seconds, so a server that hangs cannot stop the rollback.
api_answers() {
  started=$(date +%s)
  while [ $(($(date +%s) - started)) -lt "$wait_seconds" ]; do
    code=$(curl --silent --max-time 5 --output /dev/null --write-out '%{http_code}' \
      --header "@$shared/smoke-header" --header 'Content-Type: application/json' \
      --data '{"cursor":null,"limit":1,"method":"list"}' \
      http://127.0.0.1:8080/link || true)
    [ "$code" = 200 ] && return 0
    sleep 1
  done
  return 1
}

# Puts the database back as it was before this install. The new release
# can have applied a migration before it failed, and an old release cannot
# always run on the new schema (M8 makes link columns NOT NULL). A fresh
# database gets the dump, so tables of the new release do not stay behind.
restore_backup() {
  (cd "$target" && docker compose stop server) &&
    (cd "$target" && docker compose exec -T postgres dropdb --username atode --force atode) &&
    (cd "$target" && docker compose exec -T postgres createdb --username atode atode) &&
    (cd "$target" && docker compose exec -T postgres pg_restore --username atode --dbname atode --exit-on-error) <"$backup"
}

start_release() {
  ln -sfn "$1" "$root/current"
  (cd "$root/current" && docker compose up --detach --remove-orphans) && api_answers
}

if ! start_release "$target"; then
  if [ -n "$previous" ]; then
    restored=
    if [ -n "$backup" ]; then
      restore_backup ||
        fail "release $release failed, and the restore of $backup failed. Current still points at $release and its server is stopped. Restore by hand (docs/deployment.md), then start $previous."
      restored=" The database is restored from $backup."
    fi
    if start_release "$previous"; then
      fail "release $release did not start or its API did not answer.$restored Current is rolled back to $previous."
    fi
    fail "release $release failed, and the rollback to $previous failed too. Check docker compose logs."
  fi
  # No release to go back to: stop the broken one and leave nothing current.
  (cd "$target" && docker compose down) || true
  rm -f "$root/current"
  fail "release $release did not start or its API did not answer on 127.0.0.1:8080."
fi

installed=yes
# The image is loaded; the archive only fills the disk.
rm -f "$target/image.tar.gz"
rm -rf "$incoming"
echo "Installed $release ($image_id)."
