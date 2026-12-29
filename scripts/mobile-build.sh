#!/bin/sh
# Build the release APK of the mobile app into build/mobile/ (GH18-AC6):
# atode-mobile-<version>.apk and SHA256SUMS. The release workflow runs it
# on Linux; it also runs on a Mac.
#
# The APK is signed with the debug key of the build machine: the owner has
# no upload key for us yet (V2 spec, Q5). The build number comes from the
# version (MAJOR*10000 + MINOR*100 + PATCH), so a later release has a
# higher versionCode.
set -eu
cd "$(git rev-parse --show-toplevel)"
app=apps/mobile
out=${ATODE_MOBILE_OUT:-build/mobile}
version=$(sed -n 's/^version:[[:space:]]*\([^[:space:]]*\)[[:space:]]*$/\1/p' "$app/pubspec.yaml")
case $version in
  [0-9]*.[0-9]*.[0-9]*) ;;
  *)
    echo "mobile-build.sh: $app/pubspec.yaml has no version." >&2
    exit 1
    ;;
esac
major=${version%%.*}
rest=${version#*.}
minor=${rest%%.*}
patch=${rest#*.}
build_number=$((major * 10000 + minor * 100 + patch))

scripts/mobile-check.sh

export FLUTTER_SUPPRESS_ANALYTICS=true
# Only Flutter, which mobile-check.sh installed (see the note there).
export MISE_EXEC_AUTO_INSTALL=false
(cd "$app" && mise exec -- flutter build apk --release \
  --build-name "$version" --build-number "$build_number" --suppress-analytics)

# GH60-AC14: the APK holds the Inter files of the theme package and their
# license, so the app needs no font from the network.
built=$app/build/app/outputs/flutter-apk/app-release.apk
# The App Link of a release names the production host only (GH-22).
python3 scripts/check_app_link.py "$built"
for file in OFL.txt Inter-Regular.ttf Inter-Medium.ttf Inter-SemiBold.ttf \
  Inter-Bold.ttf Inter-ExtraBold.ttf Inter-Italic.ttf; do
  if ! unzip -p "$built" "assets/flutter_assets/packages/atode_theme/fonts/$file" |
    cmp -s - "packages/atode_theme/fonts/$file"; then
    echo "mobile-build.sh: the APK does not hold packages/atode_theme/fonts/$file." >&2
    exit 1
  fi
done

mkdir -p "$out"
apk=atode-mobile-$version.apk
cp "$built" "$out/$apk"
(
  cd "$out"
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$apk" >SHA256SUMS
  else
    shasum -a 256 "$apk" >SHA256SUMS
  fi
)
echo "Wrote $out/$apk (versionCode $build_number). It is signed with the debug key of this machine, not an upload key."
