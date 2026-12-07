#!/bin/sh
# Generate the Serverpod code of packages/atode_server and atode_client with
# the pinned serverpod_cli. Pass create-migration to also write a migration.
#
# The CLI version must match the serverpod packages in pubspec.lock. 3.4.14
# (2026-12-05) is inside the 7-day supply-chain quarantine, so we pin 3.4.13.
# A global activation pins only the CLI itself, not its dependencies: check
# ~/.pub-cache/global_packages/serverpod_cli/pubspec.lock against the 7-day
# rule after a new activation.
set -eu
version=3.4.13
cd "$(git rev-parse --show-toplevel)/packages/atode_server"

pub_bin="${PUB_CACHE:-$HOME/.pub-cache}/bin"
PATH="$PATH:$pub_bin"
if ! serverpod version 2>/dev/null | grep -qx "Serverpod version: $version"; then
  dart pub global activate serverpod_cli "$version"
fi

serverpod generate
if [ "${1:-}" = "create-migration" ]; then
  shift
  serverpod create-migration "$@"
fi
# The generator writes its own layout; keep the repository format gate green.
dart format lib/src/generated test/integration/test_tools ../atode_client/lib/src/protocol >/dev/null
