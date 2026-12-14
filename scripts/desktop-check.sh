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

# GH59-AC1, GH59-AC2: the owner's app ID (2026-12-14) on macOS and Linux.
id=com.nakamadevs.atode.desktop
desktop="$root/apps/desktop"
for want in \
  "macos/Runner/Configs/AppInfo.xcconfig:PRODUCT_BUNDLE_IDENTIFIER = $id" \
  "linux/CMakeLists.txt:set(APPLICATION_ID \"$id\")"; do
  file=${want%%:*}
  if ! grep -F -x -q "${want#*:}" "$desktop/$file"; then
    echo "desktop-check.sh: apps/desktop/$file must set the app ID $id." >&2
    exit 1
  fi
done
tests=$(grep -F -c "PRODUCT_BUNDLE_IDENTIFIER = $id.RunnerTests;" \
  "$desktop/macos/Runner.xcodeproj/project.pbxproj" || true)
if [ "$tests" -ne 3 ]; then
  echo "desktop-check.sh: the RunnerTests target must use $id.RunnerTests." >&2
  exit 1
fi
if grep -r -l -E 'dev\.nakamadevs\.atode(\.desktop|Desktop)' \
  "$desktop/macos" "$desktop/linux" "$desktop/lib"; then
  echo "desktop-check.sh: the files above still have the old desktop ID." >&2
  exit 1
fi
echo "Desktop app ID: $id."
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
