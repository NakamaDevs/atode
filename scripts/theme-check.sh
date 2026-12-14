#!/bin/sh
# Check the theme package of the Flutter apps (#60): resolve from
# packages/atode_theme/pubspec.lock, then analyze (infos fail too), check
# the format, and run the tests.
#
# Flutter comes from the pin in apps/desktop/mise.toml, never from the
# PATH. apps/mobile has the same pin. Every Flutter call runs with
# analytics off. The build folder goes first: `flutter test` does not see
# that a file left an asset folder, and a font that is not there must fail
# GH60-AC4.
set -eu
root=$(git rev-parse --show-toplevel)
export FLUTTER_SUPPRESS_ANALYTICS=true
cd "$root/apps/desktop"
mise install --quiet http:flutter
bin=$(dirname "$(mise which flutter)")
cd "$root/packages/atode_theme"
"$bin/flutter" --disable-analytics >/dev/null
rm -rf build
"$bin/flutter" pub get --enforce-lockfile --suppress-analytics
"$bin/flutter" analyze --fatal-infos --suppress-analytics
"$bin/dart" format --output=none --set-exit-if-changed lib test
"$bin/flutter" test --suppress-analytics
