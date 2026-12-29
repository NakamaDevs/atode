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
# Signing option A: the archive has an ad hoc signature and needs no
# certificate. The export signs the app with the distribution certificate and
# the profiles in Apple's cloud, with the API key (-allowProvisioningUpdates).
# Only the export gets the key: with automatic signing, the archive also used
# a development certificate from the API, and a new runner has none, until
# the account had the maximum number (GH21-AC19). This script never prints
# the key or the IDs.
#
# The fastlane lane `ios testflight_internal` (#157) uses four steps of it,
# and they need no key:
#
#   mobile-testflight.sh prepare <version> <build>
#   mobile-testflight.sh sign-archive <Atode.xcarchive>
#   mobile-testflight.sh check-archive <Atode.xcarchive> <version> <build>
#   mobile-testflight.sh check-ipa <Atode.ipa> <version> <build>
set -eu
cd "$(git rev-parse --show-toplevel)"
app=apps/mobile
app_store_id=6847145624
team=SZP43QR59Q
group=group.com.nakamadevs.atode
passkey_domain=webcredentials:atode.nakamadevs.com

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

# Sign the archive ad hoc, from the inside to the outside (GH21-AC19). Xcode
# refuses this signature for a target that has entitlements and no profile, so
# xcodebuild does not sign. The export reads the entitlements from this
# signature, and an archive with no signature has none. Uses $archive.
sign_archive() {
  built=$archive/Products/Applications/Runner.app
  extension=$built/PlugIns/ShareExtension.appex
  for code in "$built"/Frameworks/*; do
    codesign --force --sign - --timestamp=none "$code"
  done
  codesign --force --sign - --timestamp=none \
    --entitlements "$app/ios/ShareExtension/ShareExtension.entitlements" "$extension"
  codesign --force --sign - --timestamp=none \
    --entitlements "$app/ios/Runner/Runner.entitlements" "$built"
  codesign --verify --strict --deep "$built"
}

# Check the app $1 and its extension; $2 names their source in the output.
# Uses $version and $build.
check_app() {
  built=$1
  extension=$built/PlugIns/ShareExtension.appex
  if [ ! -d "$extension" ]; then
    echo "mobile-testflight.sh: the $2 has no ShareExtension.appex." >&2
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
    rights=$(codesign -d --entitlements - --xml "$bundle" 2>/dev/null || true)
    case $rights in
      *"<string>$group</string>"*) ;;
      *)
        echo "mobile-testflight.sh: $id is not signed with the App Group." >&2
        exit 1
        ;;
    esac
    echo "$2: $id $short ($number), App Group $group"
    # The passkey sign-in needs the domain in the app (GH21-AC20).
    if [ "$bundle" = "$built" ]; then
      case $rights in
        *"<string>$passkey_domain</string>"*) echo "$2: $id has $passkey_domain" ;;
        *)
          echo "mobile-testflight.sh: $id has no $passkey_domain." >&2
          exit 1
          ;;
      esac
    fi
  done
}

# Check the exported app before the upload (GH21-AC20). Uses $ipa, $version,
# and $build.
check_ipa() {
  opened=$(mktemp -d)
  ditto -x -k "$ipa" "$opened"
  check_app "$opened/Payload/Runner.app" "exported app"
  for bundle in "$built" "$extension"; do
    id=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$bundle/Info.plist")
    if ! codesign -dvv "$bundle" 2>&1 | grep -q "^TeamIdentifier=$team\$"; then
      echo "mobile-testflight.sh: $id is not signed by the team $team." >&2
      exit 1
    fi
    codesign -dvv "$bundle" 2>&1 | grep -E '^(Authority|TeamIdentifier)=' | sed "s/^/exported app: $id /"
  done
  rm -rf "$opened"
}

# Uses $archive, $version, and $build.
check_archive() {
  # Check the archive before the export.
  check_app "$archive/Products/Applications/Runner.app" archive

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
  sign-archive)
    archive=${2:?}
    sign_archive
    exit 0
    ;;
  check-archive)
    archive=${2:?} version=${3:?} build=${4:?}
    check_archive
    exit 0
    ;;
  check-ipa)
    ipa=${2:?} version=${3:?} build=${4:?}
    check_ipa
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
  DEVELOPMENT_TEAM="$ATODE_IOS_TEAM" CODE_SIGNING_ALLOWED=NO \
  archive -quiet

sign_archive
check_archive

# Sign the app for distribution. $1 is the destination: export writes a local
# .ipa, and upload sends the app to App Store Connect.
export_archive() {
  python3 scripts/testflight.py export-options --team "$ATODE_IOS_TEAM" --destination "$1" >"$work/$1.plist"
  xcodebuild -exportArchive -archivePath "$archive" \
    -exportOptionsPlist "$work/$1.plist" \
    -exportPath "$work/$1" \
    -allowProvisioningUpdates \
    -authenticationKeyPath "$ASC_KEY_PATH" \
    -authenticationKeyID "$ASC_KEY_ID" \
    -authenticationKeyIssuerID "$ASC_ISSUER_ID"
}

# An upload leaves no app to check, so the first export stays here. The second
# one signs the same archive with the same options.
export_archive export
ipa=$(find "$work/export" -name '*.ipa')
check_ipa
export_archive upload
echo "Uploaded Atode $version ($build) to App Store Connect."

python3 scripts/testflight.py status --app-id "$app_store_id" --version "$version" --build "$build"
