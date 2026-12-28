#!/bin/sh
# Check the mobile app (V2-AC5, GH18-AC5): resolve from
# apps/mobile/pubspec.lock, analyze (infos fail too), check the format, run
# the tests, and fail when the committed Pigeon output differs from a fresh
# generation.
#
#   mobile-check.sh          the full check
#   mobile-check.sh pigeon   only write the Pigeon output again
#
# Flutter comes from the pin in apps/mobile/mise.toml (V2-AC3), never from
# the PATH. Every Flutter call runs with analytics off.
set -eu
root=$(git rev-parse --show-toplevel)
cd "$root/apps/mobile"
export FLUTTER_SUPPRESS_ANALYTICS=true
mise install --quiet http:flutter
# `mise exec` would install every missing tool of the merged config (the
# root one too). The release job has only the tools it needs, and an
# install of the others can fail on the anonymous GitHub API limit.
export MISE_EXEC_AUTO_INSTALL=false
flutter() {
  mise exec -- flutter "$@"
}
generated="lib/src/pigeon/share_api.g.dart android/app/src/main/kotlin/com/nakamadevs/atode/ShareApi.g.kt ios/Runner/ShareApi.g.swift"

pigeon() {
  mise exec -- dart run pigeon --input pigeons/share.dart
  # Pigeon does not format its Dart output; the format check reads it.
  mise exec -- dart format lib/src/pigeon >/dev/null
}

flutter --disable-analytics >/dev/null
flutter --version --suppress-analytics
flutter pub get --enforce-lockfile --suppress-analytics
if [ "${1:-}" = pigeon ]; then
  pigeon
  exit 0
fi

# The theme package first (#60): its tests check the two themes and the
# bundled Inter files. These are the steps of scripts/theme-check.sh with
# the Flutter pin of this app: the release job of the mobile app trusts
# only apps/mobile/mise.toml.
bin=$(dirname "$(mise which flutter)")
(
  cd "$root/packages/atode_theme"
  rm -rf build
  "$bin/flutter" pub get --enforce-lockfile --suppress-analytics
  "$bin/flutter" analyze --fatal-infos --suppress-analytics
  "$bin/dart" format --output=none --set-exit-if-changed lib test
  "$bin/flutter" test --suppress-analytics
)
# `flutter test` does not see that a file left an asset folder of a
# package. The old copy must not hide a missing font (GH60-AC13).
rm -rf build/unit_test_assets
flutter analyze --fatal-infos --suppress-analytics

# GH19-AC8: the Share Extension is one Swift file of at most 120 lines,
# with no Flutter (V2-AC14).
set -- ios/ShareExtension/*.swift
if [ "$#" -ne 1 ] || [ ! -f "$1" ]; then
  echo "mobile-check.sh: ios/ShareExtension must have exactly one Swift file." >&2
  exit 1
fi
lines=$(wc -l <"$1" | tr -d ' ')
if [ "$lines" -gt 120 ]; then
  echo "mobile-check.sh: $1 has $lines lines; the limit is 120." >&2
  exit 1
fi
# The E2E also checks that the built extension links no Flutter framework.
if grep -E -q '^[[:space:]]*import[[:space:]]+Flutter' "$1"; then
  echo "mobile-check.sh: ios/ShareExtension must not use Flutter." >&2
  exit 1
fi
echo "Share Extension: one Swift file, $lines lines, no Flutter."

# GH20-AC8: Android backup and device transfer leave out the secure store.
res=android/app/src/main/res/xml
manifest=android/app/src/main/AndroidManifest.xml
for rule in 'android:fullBackupContent="@xml/backup_rules"' \
  'android:dataExtractionRules="@xml/data_extraction_rules"'; do
  if ! grep -F -q "$rule" "$manifest"; then
    echo "mobile-check.sh: $manifest must set $rule." >&2
    exit 1
  fi
done
# GH-169: they also leave out the share inbox.
for exclude in \
  '<exclude domain="sharedpref" path="FlutterSecureStorage.xml"/>' \
  '<exclude domain="sharedpref" path="FlutterSecureKeyStorage.xml"/>' \
  '<exclude domain="file" path="inbox"/>'; do
  for file in "$res/backup_rules.xml" "$res/data_extraction_rules.xml"; do
    want=1
    case "$file" in *data_extraction*) want=2 ;; esac
    found=$(grep -F -c "$exclude" "$file" || true)
    if [ "$found" -ne "$want" ]; then
      echo "mobile-check.sh: $file must have $exclude ($want times)." >&2
      exit 1
    fi
  done
done
echo "Android backup: the secure store and the share inbox are excluded."
mise exec -- dart format --output=none --set-exit-if-changed lib test integration_test pigeons
flutter test --suppress-analytics

# The Pigeon drift check: generate again, then compare with Git.
# shellcheck disable=SC2086 # $generated is a list of paths.
before=$(cat $generated | cksum)
pigeon
# shellcheck disable=SC2086
after=$(cat $generated | cksum)
if [ "$before" != "$after" ]; then
  # shellcheck disable=SC2086
  git --no-pager diff --stat -- $generated >&2
  echo "mobile-check.sh: the Pigeon output is not the output of pigeons/share.dart. Run mise run mobile:pigeon and commit it." >&2
  exit 1
fi
echo "Pigeon output matches pigeons/share.dart."
