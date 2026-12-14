#!/bin/sh
# Generate the Serverpod code of packages/atode_server and atode_client with
# the pinned Serverpod CLI. Pass create-migration to also write a migration.
#
# scripts/serverpod.sh runs the CLI from the lockfile of tools/serverpod_cli.
# Its version must be the same as the serverpod packages in pubspec.lock.
set -eu
root=$(git rev-parse --show-toplevel)
cd "$root/packages/atode_server"

"$root/scripts/serverpod.sh" generate
if [ "${1:-}" = "create-migration" ]; then
  shift
  "$root/scripts/serverpod.sh" create-migration "$@"
fi
# The generator writes its own layout; keep the repository format gate green.
dart format lib/src/generated test/integration/test_tools ../atode_client/lib/src/protocol >/dev/null
