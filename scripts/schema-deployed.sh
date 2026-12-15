#!/bin/sh
# Check the schema of the deployed Atode database (GH51-AC26).
#
# One deploy can apply more than one migration. This check proves, after
# such a deploy, that the database is at the newest migration of this
# checkout and that the parts of each migration are there:
#
# - the tables `backup_report` (#71) and `oauth_client` (#51);
# - the column `client.oauthClientId` (#51);
# - the column `link.customAttributes` as jsonb, and its GIN index
#   `link_custom_attributes_idx` with jsonb_path_ops (#41). That column is
#   not in a Serverpod model, so a later migration could drop it;
# - the index `link_account_saved_at_idx` on `link` (#77).
#
# The SQL runs in a read-only transaction with psql over ssh. It reads the
# schema catalogs and the version row of Serverpod. It reads no row of a
# person, and it writes nothing.
#
# The output goes to stdout and to <evidence>/schema-deployed-output.txt.
# scripts/atode-hosts.sh sets the ssh host. ATODE_EVIDENCE_DIR (default
# build/evidence) exists for the tests.
# shellcheck source=/dev/null # scripts/atode-hosts.sh, read from this directory
. "$(dirname "$0")/atode-hosts.sh"
set -eu
cd "$(git rev-parse --show-toplevel 2>/dev/null || pwd)"

host=$ATODE_DEPLOY_HOST
evidence=${ATODE_EVIDENCE_DIR:-build/evidence}
mkdir -p "$evidence"
out=$evidence/schema-deployed-output.txt
: >"$out"
failed=0
newest=$(awk 'NF { last = $1 } END { print last }' \
  packages/atode_server/migrations/migration_registry.txt)

say() {
  printf '%s\n' "$*" | tee -a "$out"
}
check() { # check <ok?> <text when it passes> <text when it fails>
  if [ "$1" = yes ]; then say "PASS $2"; else say "FAIL $3"; failed=1; fi
}
has() { # has <fixed text of one whole row>
  printf '%s\n' "$rows" | grep -qxF "$1" && echo yes || echo no
}

say "Atode schema check of $host, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
if rows=$(ssh "$host" "cd atode/current && docker compose exec -T postgres psql --username atode --dbname atode --quiet --tuples-only --no-align --set ON_ERROR_STOP=1" <<'SQL'
BEGIN TRANSACTION READ ONLY;
SELECT 'migration ' || version FROM serverpod_migrations WHERE module = 'atode';
SELECT 'table ' || tablename FROM pg_tables
  WHERE schemaname = 'public' AND tablename IN ('backup_report', 'oauth_client')
  ORDER BY tablename;
SELECT 'column ' || table_name || '.' || column_name || ' ' || data_type
  FROM information_schema.columns
  WHERE table_schema = 'public'
    AND ((table_name = 'client' AND column_name = 'oauthClientId')
      OR (table_name = 'link' AND column_name = 'customAttributes'))
  ORDER BY table_name;
SELECT 'index ' || indexdef FROM pg_indexes
  WHERE schemaname = 'public'
    AND indexname IN ('link_custom_attributes_idx', 'link_account_saved_at_idx')
  ORDER BY indexname DESC;
COMMIT;
SQL
); then
  check "$(has "migration $newest")" \
    "the database is at the migration $newest" \
    "the database is not at the migration $newest"
  for table in backup_report oauth_client; do
    check "$(has "table $table")" \
      "the table $table exists" "the table $table does not exist"
  done
  check "$(has 'column client.oauthClientId text')" \
    "the column client.oauthClientId exists" \
    "the column client.oauthClientId does not exist"
  check "$(has 'column link.customAttributes jsonb')" \
    "the column link.customAttributes is jsonb" \
    "the column link.customAttributes is not jsonb"
  index='link_custom_attributes_idx is a GIN index with jsonb_path_ops'
  if printf '%s\n' "$rows" |
    grep -q '^index CREATE INDEX link_custom_attributes_idx ON public\.link USING gin ("customAttributes" jsonb_path_ops)$'; then
    check yes "the index $index" ""
  else
    check no "" "the index link_custom_attributes_idx is not a GIN index with jsonb_path_ops"
  fi
  check "$(has 'index CREATE INDEX link_account_saved_at_idx ON public.link USING btree ("accountId", "savedAt")')" \
    "the index link_account_saved_at_idx is on accountId and savedAt" \
    "the index link_account_saved_at_idx is not on accountId and savedAt"
else
  check no "" "the schema query did not run"
fi

if [ "$failed" = 0 ]; then
  say "Schema check passed."
else
  say "Schema check FAILED."
  exit 1
fi
