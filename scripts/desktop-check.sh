#!/bin/sh
# Check the desktop app (GH30-AC3): resolve from apps/desktop/pubspec.lock,
# then analyze (infos fail too), check the format, and run the tests.
#
# Flutter comes from the pin in apps/desktop/mise.toml (GH30-AC1), never
# from the PATH. Every Flutter call runs with analytics off.
#
# The theme package of the app comes first (#60, scripts/theme-check.sh).
set -eu
root=$(git rev-parse --show-toplevel)
"$root/scripts/theme-check.sh"
cd "$root/apps/desktop"
export FLUTTER_SUPPRESS_ANALYTICS=true
mise install --quiet http:flutter
flutter() {
  mise exec -- flutter "$@"
}
flutter --disable-analytics >/dev/null
flutter --version --suppress-analytics
flutter pub get --enforce-lockfile --suppress-analytics
flutter analyze --fatal-infos --suppress-analytics
mise exec -- dart format --output=none --set-exit-if-changed lib test integration_test
flutter test --suppress-analytics
