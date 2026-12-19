#!/bin/sh
# Build the atode CLI (GH34-AC2).
#
# Compiles packages/atode_cli/bin/atode.dart for Linux x64 and Linux arm64
# (Dart cross-compiles to Linux from Linux and from macOS) and writes
#   build/cli/atode-cli-<version>-linux-<arch>.tar.gz  (one file: atode)
#   build/cli/SHA256SUMS
# On an Apple Silicon Mac it also writes build/cli/atode-macos-arm64 for
# local use. That file is not a release asset: the macOS release binary
# comes from a macOS runner.
#
# With the argument `macos` (GH50-AC1) it builds only the release archive for
# Apple Silicon:
#   build/cli/atode-cli-<version>-macos-arm64.tar.gz  (one file: atode)
# It needs an Apple Silicon Mac, because Dart cross-compiles only to Linux.
# It leaves SHA256SUMS alone: the release workflow adds the archive there
# (scripts/release.py sums).
#
# ATODE_CLI_OUT replaces build/cli. The script runs the binary of this
# computer and fails when `atode --version` is not the pubspec version.
set -eu
mode=${1:-linux}
case $mode in
  linux | macos) ;;
  *)
    echo "cli-build.sh: unknown argument '$mode'. Use no argument, or 'macos'." >&2
    exit 2
    ;;
esac
cd "$(git rev-parse --show-toplevel)"
sh scripts/dart-packages-check.sh
package=packages/atode_cli
out=${ATODE_CLI_OUT:-build/cli}
version=$(sed -n 's/^version:[[:space:]]*\([^[:space:]]*\)[[:space:]]*$/\1/p' "$package/pubspec.yaml")
case $version in
  [0-9]*.[0-9]*.[0-9]*) ;;
  *)
    echo "cli-build.sh: $package/pubspec.yaml has no version." >&2
    exit 1
    ;;
esac
if [ "$mode" = macos ]; then
  if [ "$(uname -s)-$(uname -m)" != Darwin-arm64 ]; then
    echo "cli-build.sh: the macOS archive needs an Apple Silicon Mac." >&2
    exit 1
  fi
  mkdir -p "$out"
  rm -f "$out"/atode-cli-*-macos-arm64.tar.gz
  work=$(mktemp -d)
  trap 'rm -rf "$work"' EXIT
  dart compile exe --output "$work/atode" "$package/bin/atode.dart"
  printed=$("$work/atode" --version)
  if [ "$printed" != "atode $version" ]; then
    echo "cli-build.sh: the binary prints '$printed', not 'atode $version'." >&2
    exit 1
  fi
  COPYFILE_DISABLE=1 tar -czf "$out/atode-cli-$version-macos-arm64.tar.gz" -C "$work" atode
  echo "Built the macOS arm64 CLI $version in $out"
  exit 0
fi
# Remove only what an earlier run made, so an old archive of another
# version is not a release asset. Never the folder: a wrong ATODE_CLI_OUT
# must not delete other files.
mkdir -p "$out"
rm -f "$out"/atode-cli-*.tar.gz "$out/SHA256SUMS" "$out/atode-macos-arm64"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
for arch in x64 arm64; do
  mkdir -p "$work/$arch"
  dart compile exe --target-os linux --target-arch "$arch" \
    --output "$work/$arch/atode" "$package/bin/atode.dart"
  # COPYFILE_DISABLE keeps macOS tar from adding ._ files to the archive.
  COPYFILE_DISABLE=1 tar -czf "$out/atode-cli-$version-linux-$arch.tar.gz" -C "$work/$arch" atode
done
host=
case "$(uname -s)-$(uname -m)" in
  Darwin-arm64)
    dart compile exe --output "$out/atode-macos-arm64" "$package/bin/atode.dart"
    host=$out/atode-macos-arm64
    ;;
  Linux-x86_64) host=$work/x64/atode ;;
  Linux-aarch64 | Linux-arm64) host=$work/arm64/atode ;;
esac
(
  cd "$out"
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum atode-cli-*.tar.gz >SHA256SUMS
  else
    shasum -a 256 atode-cli-*.tar.gz >SHA256SUMS
  fi
)
if [ -n "$host" ]; then
  printed=$("$host" --version)
  if [ "$printed" != "atode $version" ]; then
    echo "cli-build.sh: the binary prints '$printed', not 'atode $version'." >&2
    exit 1
  fi
fi
echo "Built the CLI $version in $out"
