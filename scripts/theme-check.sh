#!/bin/sh
# Check the theme package of the Flutter apps (#60): resolve from
# packages/atode_theme/pubspec.lock, then analyze (infos fail too), check
# the format, and run the tests.
#
#   theme-check.sh           use the Flutter pin of apps/desktop
#   theme-check.sh mobile    use the Flutter pin of apps/mobile
#
# Flutter comes from the mise.toml of that app, never from the PATH. The
# two apps have the same pin, and a release job trusts only the file of
# its app. Every Flutter call runs with analytics off. The build folder
# goes first: `flutter test` does not see that a file left an asset folder,
# and a font that is not there must fail GH60-AC4.
set -eu
root=$(git rev-parse --show-toplevel)
export FLUTTER_SUPPRESS_ANALYTICS=true
app=${1:-desktop}
case $app in
  desktop | mobile) ;;
  *)
    echo "usage: theme-check.sh [desktop|mobile]" >&2
    exit 2
    ;;
esac
cd "$root/apps/$app"
mise install --quiet http:flutter
bin=$(dirname "$(mise which flutter)")
cd "$root/packages/atode_theme"
"$bin/flutter" --disable-analytics >/dev/null
rm -rf build
"$bin/flutter" pub get --enforce-lockfile --suppress-analytics
"$bin/flutter" analyze --fatal-infos --suppress-analytics
"$bin/dart" format --output=none --set-exit-if-changed lib test
"$bin/flutter" test --suppress-analytics
