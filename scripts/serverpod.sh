#!/bin/sh
# Run the pinned Serverpod CLI: scripts/serverpod.sh <arguments>.
#
# The CLI comes from tools/serverpod_cli. That package has a pubspec.lock,
# so the CLI and each package that it loads have a fixed version and a
# checksum. `dart pub global activate` takes the newest dependencies each
# time. The script does not change the working directory, so a command
# such as `generate` works in packages/atode_server.
#
# The CLI sends usage data to PostHog unless it gets --no-analytics. This
# script always gives it.
set -eu

# The CLI asks the `flutter` on PATH for its Dart SDK, and builds the server
# with that SDK when it finds one. A Flutter outside this repository can
# have an older Dart than mise.toml pins, and then the server does not
# compile. The server has no Flutter app, so each folder with a `flutter`
# leaves PATH, and the CLI uses the Dart SDK that runs it.
#
# The CLI stops when it finds no `flutter`, unless it runs in CI. So this
# script sets CI=true. In CI mode the CLI also asks no question, opens no
# browser, and sends no desktop notification.
export CI=true
clean=
old_ifs=$IFS
IFS=:
for dir in $PATH; do
  if [ -n "$dir" ] && [ ! -x "$dir/flutter" ]; then
    clean=${clean:+$clean:}$dir
  fi
done
IFS=$old_ifs
PATH=$clean
if ! command -v dart >/dev/null 2>&1; then
  echo "serverpod.sh: no dart on PATH. Use: mise exec -- scripts/serverpod.sh" >&2
  exit 1
fi

root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
tool="$root/tools/serverpod_cli"
config="$tool/.dart_tool/package_config.json"

# Resolve again when the lockfile is newer than the last resolution. The
# output goes to stderr: stdout belongs to the CLI (the MCP server uses it).
if [ ! -f "$config" ] || [ "$tool/pubspec.lock" -nt "$config" ]; then
  (cd "$tool" && dart pub get --enforce-lockfile) >&2
fi

# The folder of serverpod_cli in the pub cache, from the package
# configuration.
package=$(sed -n '/"name": "serverpod_cli"/{n;s/.*"rootUri": "file:\/\/\(.*\)",/\1/p;}' "$config")
if [ ! -f "$package/bin/serverpod_cli.dart" ]; then
  echo "serverpod.sh: serverpod_cli is not in $config" >&2
  exit 1
fi

# Dart finds the package configuration from the folder of the script that it
# runs. So the script is a link in .dart_tool/ of the tool package. The CLI
# starts itself again for `runner start`, with this script path and without
# a --packages option, and the link makes that second start work.
entry="$tool/.dart_tool/bin/serverpod.dart"
if [ "$(readlink "$entry" 2>/dev/null || true)" != "$package/bin/serverpod_cli.dart" ]; then
  mkdir -p "$tool/.dart_tool/bin"
  ln -sf "$package/bin/serverpod_cli.dart" "$entry"
fi

exec dart "$entry" --no-analytics "$@"
