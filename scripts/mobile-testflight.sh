#!/bin/sh
# Archive the iOS app and upload it to TestFlight for internal testing (#21,
# docs/specs/gh-21-testflight.md). The testflight job of release.yml runs it
# on the hosted macOS runner. It needs:
#
#   ASC_KEY_PATH       the App Store Connect API key (.p8), mode 600
#   ASC_KEY_ID         the key ID
#   ASC_ISSUER_ID      the issuer ID
#   ATODE_IOS_TEAM     the Apple team, SZP43QR59Q
#   GITHUB_RUN_NUMBER, GITHUB_RUN_ATTEMPT   for the build number (GH21-AC4)
#
# Signing option A: xcodebuild makes the certificates and the profiles in
# Apple's cloud with the API key (-allowProvisioningUpdates). This script
# never prints the key or the IDs.
#
# The fastlane lane `ios testflight_internal` (#157) uses two steps of it, and
# they need no key:
#
#   mobile-testflight.sh prepare <version> <build>
#   mobile-testflight.sh check-archive <Atode.xcarchive> <version> <build>
set -eu
cd "$(git rev-parse --show-toplevel)"
app=apps/mobile
app_store_id=6847145624

# Uses $version and $build.
prepare() {
  export FLUTTER_SUPPRESS_ANALYTICS=true
  (
    cd "$app"
    mise install --quiet http:flutter
    # Only Flutter: see the note in mobile-check.sh.
    export MISE_EXEC_AUTO_INSTALL=false
    mise exec -- flutter --disable-analytics >/dev/null
    mise exec -- flutter pub get --enforce-lockfile --suppress-analytics
    # Write the Flutter build settings for xcodebuild. xcodebuild signs.
    mise exec -- flutter build ios --release --config-only --no-codesign \
      --build-name "$version" --build-number "$build" --suppress-analytics
  )
}

# Uses $archive, $version, and $build.
check_archive() {
  # Check the archive before the upload.
  built=$archive/Products/Applications/Runner.app
  extension=$built/PlugIns/ShareExtension.appex
  if [ ! -d "$extension" ]; then
    echo "mobile-testflight.sh: the archive has no ShareExtension.appex." >&2
    exit 1
  fi
  for bundle in "$built" "$extension"; do
    short=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$bundle/Info.plist")
    number=$(/usr/libexec/PlistBuddy -c 'Print CFBundleVersion' "$bundle/Info.plist")
    id=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$bundle/Info.plist")
    if [ "$short" != "$version" ] || [ "$number" != "$build" ]; then
      echo "mobile-testflight.sh: $id is $short ($number), not $version ($build)." >&2
      exit 1
    fi
    if ! codesign -d --entitlements - --xml "$bundle" 2>/dev/null | grep -q 'group.com.nakamadevs.atode'; then
      echo "mobile-testflight.sh: $id is not signed with the App Group." >&2
      exit 1
    fi
    echo "archive: $id $short ($number), App Group group.com.nakamadevs.atode"
  done

  # The crypto inventory of the signed archive, in the job log (#21). Compare
  # it with the saved output of the unsigned archive: see
  # docs/mobile-export-compliance.md. It reads files only.
  echo "== Crypto inventory of the signed archive"
  scripts/mobile-ios-crypto-inventory.sh "$archive"
  echo "== End of the crypto inventory"
  # The answer ITSAppUsesNonExemptEncryption = NO needs the URLSession client
  # in the app (GH21-AC18). Stop before the upload if it is not there.
  if ! strings -a "$built/Frameworks/App.framework/App" |
    grep -q -F 'package:cupertino_http/src/cupertino_client.dart'; then
    echo "mobile-testflight.sh: the app does not contain the URLSession client." >&2
    exit 1
  fi
}

case ${1:-} in
  "") ;;
  prepare)
    version=${2:?} build=${3:?}
    prepare
    exit 0
    ;;
  check-archive)
    archive=${2:?} version=${3:?} build=${4:?}
    check_archive
    exit 0
    ;;
  *)
    echo "mobile-testflight.sh: unknown step $1." >&2
    exit 2
    ;;
esac

for name in ASC_KEY_PATH ASC_KEY_ID ASC_ISSUER_ID ATODE_IOS_TEAM; do
  eval "value=\${$name:-}"
  if [ -z "$value" ]; then
    echo "mobile-testflight.sh: set $name." >&2
    exit 2
  fi
done
if [ ! -f "$ASC_KEY_PATH" ]; then
  echo "mobile-testflight.sh: ASC_KEY_PATH is not a file." >&2
  exit 2
fi

version=$(sed -n 's/^version:[[:space:]]*\([^[:space:]]*\)[[:space:]]*$/\1/p' "$app/pubspec.yaml")
case $version in
  [0-9]*.[0-9]*.[0-9]*) ;;
  *)
    echo "mobile-testflight.sh: $app/pubspec.yaml has no version." >&2
    exit 1
    ;;
esac
build=$(python3 scripts/testflight.py build-number)
echo "Atode $version, build $build, team $ATODE_IOS_TEAM"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
archive=$work/Atode.xcarchive

prepare

# The Flutter build phases of the Xcode project find Flutter through
# FLUTTER_ROOT in ios/Flutter/Generated.xcconfig, which the step above wrote.
xcodebuild -workspace "$app/ios/Runner.xcworkspace" -scheme Runner \
  -configuration Release -destination generic/platform=iOS \
  -archivePath "$archive" \
  -allowProvisioningUpdates \
  -authenticationKeyPath "$ASC_KEY_PATH" \
  -authenticationKeyID "$ASC_KEY_ID" \
  -authenticationKeyIssuerID "$ASC_ISSUER_ID" \
  DEVELOPMENT_TEAM="$ATODE_IOS_TEAM" \
  archive -quiet

check_archive

python3 scripts/testflight.py export-options --team "$ATODE_IOS_TEAM" >"$work/ExportOptions.plist"
xcodebuild -exportArchive -archivePath "$archive" \
  -exportOptionsPlist "$work/ExportOptions.plist" \
  -exportPath "$work/export" \
  -allowProvisioningUpdates \
  -authenticationKeyPath "$ASC_KEY_PATH" \
  -authenticationKeyID "$ASC_KEY_ID" \
  -authenticationKeyIssuerID "$ASC_ISSUER_ID"
echo "Uploaded Atode $version ($build) to App Store Connect."

python3 scripts/testflight.py status --app-id "$app_store_id" --version "$version" --build "$build"
