#!/bin/sh
# Build and package the desktop app (#30).
#
#   desktop-build.sh linux   build/desktop/atode-desktop_<version>_amd64.deb,
#                            build/desktop/atode-desktop-<version>-linux-x64.tar.gz,
#                            and build/desktop/SHA256SUMS (GH30-AC19)
#   desktop-build.sh macos   build/desktop/Atode-<version>-macos-arm64.dmg
#                            (GH30-AC18)
#
# It runs scripts/desktop-check.sh first. Then it builds the Flutter bundle,
# checks that the bundle holds the Inter files and their license (GH60-AC6),
# compiles the atode binary of packages/atode_cli into it (GH30-AC12), and
# packages it with scripts/desktop_package.py. On Linux it starts the built
# app with --self-check under xvfb-run when xvfb-run is there (GH30-AC16),
# and installs the .deb in a fresh container when Docker is there
# (GH30-AC19, scripts/desktop-install-check.sh).
#
# The macOS app gets an ad hoc signature only: it is not signed with a
# Developer ID and not notarized. That is an owner step (docs/desktop.md).
# ATODE_DESKTOP_OUT replaces build/desktop.
set -eu
mode=${1:-}
case $mode in
  linux | macos) ;;
  *)
    echo "desktop-build.sh: give 'linux' or 'macos'." >&2
    exit 2
    ;;
esac
cd "$(git rev-parse --show-toplevel)"
root=$(pwd)
app=apps/desktop
out=${ATODE_DESKTOP_OUT:-build/desktop}
version=$(sed -n 's/^version:[[:space:]]*\([^[:space:]]*\)[[:space:]]*$/\1/p' "$app/pubspec.yaml")
case $version in
  [0-9]*.[0-9]*.[0-9]*) ;;
  *)
    echo "desktop-build.sh: $app/pubspec.yaml has no version." >&2
    exit 1
    ;;
esac
case "$mode-$(uname -s)-$(uname -m)" in
  linux-Linux-x86_64 | macos-Darwin-arm64) ;;
  *)
    echo "desktop-build.sh: build '$mode' on Linux x64 or on an Apple Silicon Mac only." >&2
    exit 1
    ;;
esac

sh scripts/dart-packages-check.sh
scripts/desktop-check.sh

export FLUTTER_SUPPRESS_ANALYTICS=true
(cd "$app" && mise exec -- flutter build "$mode" --release --suppress-analytics)

if [ "$mode" = macos ]; then
  bundle=$app/build/macos/Build/Products/Release/Atode.app
  binary=$bundle/Contents/Resources/bin/atode
  assets=$bundle/Contents/Frameworks/App.framework/Resources/flutter_assets
else
  bundle=$app/build/linux/x64/release/bundle
  binary=$bundle/bin/atode
  assets=$bundle/data/flutter_assets
fi
# GH60-AC4 and GH60-AC6: the bundle holds the Inter files of the theme
# package and their license, so the app needs no font from the network.
for file in OFL.txt Inter-Regular.ttf Inter-Medium.ttf Inter-SemiBold.ttf \
  Inter-Bold.ttf Inter-ExtraBold.ttf Inter-Italic.ttf; do
  if ! cmp -s "packages/atode_theme/fonts/$file" "$assets/packages/atode_theme/fonts/$file"; then
    echo "desktop-build.sh: the bundle does not hold packages/atode_theme/fonts/$file." >&2
    exit 1
  fi
done
mkdir -p "$(dirname "$binary")"
# The workspace Dart of the root mise.toml compiles the CLI, as
# scripts/cli-build.sh does.
dart compile exe --output "$binary" packages/atode_cli/bin/atode.dart
cli_version=$(sed -n 's/^version:[[:space:]]*\([^[:space:]]*\)[[:space:]]*$/\1/p' packages/atode_cli/pubspec.yaml)
printed=$("$binary" --version)
if [ "$printed" != "atode $cli_version" ]; then
  echo "desktop-build.sh: the bundled binary prints '$printed', not 'atode $cli_version'." >&2
  exit 1
fi

if [ "$mode" = macos ]; then
  # A file added to the bundle breaks the signature of the Flutter build,
  # and Apple Silicon runs no unsigned code. An ad hoc signature fixes both;
  # it is not a Developer ID signature.
  codesign --force --deep --sign - "$bundle"
  codesign --verify --deep --strict "$bundle"
  python3 scripts/desktop_package.py macos --app "$bundle" --version "$version" --out "$out"
  exit 0
fi

python3 scripts/desktop_package.py linux --bundle "$bundle" --version "$version" \
  --icon apps/chrome_extension/web/icons/atode-128.png --out "$out"
if command -v xvfb-run >/dev/null 2>&1; then
  home=$(mktemp -d)
  trap 'rm -rf "$home"' EXIT
  ATODE_HOME=$home xvfb-run -a "$root/$bundle/atode-desktop" --self-check
else
  echo "desktop-build.sh: xvfb-run is not installed, so the self-check did not run." >&2
fi
if command -v docker >/dev/null 2>&1; then
  scripts/desktop-install-check.sh "$out"
else
  echo "desktop-build.sh: Docker is not there, so the install check did not run." >&2
fi
