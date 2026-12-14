#!/bin/sh
# Build the iOS simulator app of the mobile app into build/mobile/ (#19,
# GH19-AC9): atode-mobile-<version>-ios-simulator.zip with Atode.app.
#
# The release workflow runs it in the macOS job, after the Linux job ran
# the mobile check. It is a debug build, because the simulator cannot run
# release builds. It has no team and no device signature: it installs only
# on a simulator (`xcrun simctl install`).
set -eu
cd "$(git rev-parse --show-toplevel)"
app=apps/mobile
out=${ATODE_MOBILE_OUT:-build/mobile}
version=$(sed -n 's/^version:[[:space:]]*\([^[:space:]]*\)[[:space:]]*$/\1/p' "$app/pubspec.yaml")
case $version in
  [0-9]*.[0-9]*.[0-9]*) ;;
  *)
    echo "mobile-build-ios.sh: $app/pubspec.yaml has no version." >&2
    exit 1
    ;;
esac
major=${version%%.*}
rest=${version#*.}
minor=${rest%%.*}
patch=${rest#*.}
build_number=$((major * 10000 + minor * 100 + patch))

export FLUTTER_SUPPRESS_ANALYTICS=true
(
  cd "$app"
  mise install --quiet http:flutter
  # Only Flutter: see the note in mobile-check.sh.
  export MISE_EXEC_AUTO_INSTALL=false
  mise exec -- flutter --disable-analytics >/dev/null
  mise exec -- flutter pub get --enforce-lockfile --suppress-analytics
  mise exec -- flutter build ios --simulator --debug \
    --build-name "$version" --build-number "$build_number" --suppress-analytics
)

built=$app/build/ios/iphonesimulator/Runner.app
if [ ! -d "$built/PlugIns/ShareExtension.appex" ]; then
  echo "mobile-build-ios.sh: $built has no ShareExtension.appex." >&2
  exit 1
fi
# GH60-AC14: the app holds the Inter files of the theme package and their
# license, so it needs no font from the network.
assets=$built/Frameworks/App.framework/flutter_assets
for file in OFL.txt Inter-Regular.ttf Inter-Medium.ttf Inter-SemiBold.ttf \
  Inter-Bold.ttf Inter-ExtraBold.ttf Inter-Italic.ttf; do
  if ! cmp -s "packages/atode_theme/fonts/$file" "$assets/packages/atode_theme/fonts/$file"; then
    echo "mobile-build-ios.sh: the app does not hold packages/atode_theme/fonts/$file." >&2
    exit 1
  fi
done
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
ditto "$built" "$stage/Atode.app"
mkdir -p "$out"
zip=atode-mobile-$version-ios-simulator.zip
rm -f "$out/$zip"
ditto -c -k --sequesterRsrc --keepParent "$stage/Atode.app" "$out/$zip"
echo "Wrote $out/$zip (build $build_number). It runs only on the iOS simulator."
