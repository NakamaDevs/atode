#!/bin/sh
# Build the Play App Bundle of the mobile app (GH67-AC2):
# build/mobile/atode-mobile-<version>.aab and SHA256SUMS.aab.
#
# Play refuses a bundle signed with a debug key, so this script needs the
# upload keystore: ATODE_ANDROID_KEYSTORE (a file) and
# ATODE_ANDROID_KEYSTORE_PASSWORD. android/app/build.gradle.kts reads them.
# After the build, the script checks that the certificate of the bundle is
# the upload key, and keeps no bundle if it is not.
#
# The version code is ATODE_ANDROID_BUILD_NUMBER when set, because Play
# refuses a version code that it already has. Otherwise it comes from the
# version, as in mobile-build.sh. The verify job of the release runs the
# app checks, so this script does not run them again.
set -eu
cd "$(git rev-parse --show-toplevel)"
app=apps/mobile
out=${ATODE_MOBILE_OUT:-build/mobile}
# The SHA-256 of the upload key (docs/specs/gh-22-mobile-sign-in.md).
upload_key=46:36:AB:C9:01:A8:76:AE:91:5D:93:28:A8:C2:1F:8A:88:79:72:5C:7A:B2:53:F5:64:A7:7B:2E:01:83:B8:4A

fail() {
  echo "mobile-bundle.sh: $1" >&2
  exit 1
}

keystore=${ATODE_ANDROID_KEYSTORE:-}
[ -n "$keystore" ] || fail "set ATODE_ANDROID_KEYSTORE to the upload keystore. Play refuses a debug-signed bundle."
[ -f "$keystore" ] || fail "ATODE_ANDROID_KEYSTORE names no file."
[ -n "${ATODE_ANDROID_KEYSTORE_PASSWORD:-}" ] || fail "set ATODE_ANDROID_KEYSTORE_PASSWORD for ATODE_ANDROID_KEYSTORE."

version=$(sed -n 's/^version:[[:space:]]*\([^[:space:]]*\)[[:space:]]*$/\1/p' "$app/pubspec.yaml")
case $version in
  [0-9]*.[0-9]*.[0-9]*) ;;
  *) fail "$app/pubspec.yaml has no version." ;;
esac
if [ -n "${ATODE_ANDROID_BUILD_NUMBER:-}" ]; then
  case $ATODE_ANDROID_BUILD_NUMBER in
    *[!0-9]*) fail "ATODE_ANDROID_BUILD_NUMBER must be a whole number." ;;
  esac
  build_number=$ATODE_ANDROID_BUILD_NUMBER
else
  major=${version%%.*}
  rest=${version#*.}
  minor=${rest%%.*}
  patch=${rest#*.}
  build_number=$((major * 10000 + minor * 100 + patch))
fi

export FLUTTER_SUPPRESS_ANALYTICS=true
(cd "$app" && mise install --quiet http:flutter)
# Only Flutter: see the note in mobile-check.sh.
export MISE_EXEC_AUTO_INSTALL=false
(cd "$app" && mise exec -- flutter pub get --enforce-lockfile --suppress-analytics)
(cd "$app" && mise exec -- flutter build appbundle --release \
  --build-name "$version" --build-number "$build_number" --suppress-analytics)

built=$PWD/$app/build/app/outputs/bundle/release/app-release.aab
[ -f "$built" ] || fail "flutter wrote no $built."
found=$(keytool -printcert -jarfile "$built" | sed -n 's/^[[:space:]]*SHA256:[[:space:]]*\([0-9A-F:]*\).*/\1/p' | head -1)
if [ "$found" != "$upload_key" ]; then
  rm -f "$built"
  fail "the bundle certificate ${found:-(none)} is not the upload key $upload_key."
fi

# The App Link of a release names the production host only (GH-22).
python3 scripts/check_app_link.py "$built" || {
  rm -f "$built"
  fail "the bundle is not a release build."
}

mkdir -p "$out"
aab=atode-mobile-$version.aab
cp "$built" "$out/$aab"
(
  cd "$out"
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$aab" >SHA256SUMS.aab
  else
    shasum -a 256 "$aab" >SHA256SUMS.aab
  fi
)
echo "Wrote $out/$aab (versionCode $build_number), signed with the upload key."
