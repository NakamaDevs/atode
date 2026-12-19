#!/bin/sh
# Build the Atode server image for linux/amd64 (M7-AC1).
#
# Builds the server bundle for linux/amd64, builds the web app (M10), copies
# the files the image needs into build/server/context/, and builds
# deploy/Dockerfile there. The Dockerfile has no RUN step.
#
# Serverpod 4 has packages with build hooks: relic_native, sqlite3, and
# sqlite3_connection_pool bring native libraries (#63). `dart compile exe`
# refuses such packages, and `dart build cli` builds only for the platform
# it runs on. So the bundle is built in a linux/amd64 container of the
# official Dart image. On an Apple Silicon Mac this step runs with
# emulation. The sqlite3 hook downloads its library from the GitHub release
# of sqlite3.dart, so the build needs the network.
#
# Writes the image tag to build/server/image-tag and the local image ID to
# build/server/image-id, and prints both. The local ID is the config digest
# of the classic image store (OrbStack), for information only. The deploy
# checks the OCI manifest digest instead (scripts/image-digest.sh), because
# that is the image ID on the VM.
set -eu
cd "$(git rev-parse --show-toplevel)"
sh scripts/dart-packages-check.sh

version=$(sed -n 's/^version:[[:space:]]*\([0-9][0-9.]*\)[[:space:]]*$/\1/p' packages/atode_server/pubspec.yaml)
if [ -z "$version" ]; then
  echo "packages/atode_server/pubspec.yaml has no version." >&2
  exit 1
fi
commit=$(git rev-parse --short=12 HEAD)
release="$version-$commit"
tag="atode-server:$release"

server=packages/atode_server
out=build/server
context=$out/context
rm -rf "$context"
mkdir -p "$context/config" "$context/lib/src/generated"

# docker.io/library/dart:3.14.1 for linux/amd64, the Dart version of
# mise.toml. The image was built on 2026-11-24, outside the 7-day
# supply-chain quarantine.
dart_image=dart@sha256:ddaea0abf61380dfa3407217c088188dce3000d5c0c6592fe74d540d3a78681a

# The container gets a copy of the workspace: the files that Git knows, of
# the root and of each workspace member. So the container does not write
# into the checkout, and no ignored file goes into the build. The copy and
# the pub cache of the container are in a temporary folder outside the
# checkout: `dart analyze` reads each Dart file below the checkout.
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
src=$work/src
mkdir -p "$src" "$work/pub-cache"
members=$(sed -n '/^workspace:/,/^[^ ]/s/^  - //p' pubspec.yaml)
# shellcheck disable=SC2086 # One argument for each workspace member.
git ls-files -co --exclude-standard -z -- pubspec.yaml pubspec.lock $members |
  tar --null -T - -cf - | tar -xf - -C "$src"
# The bundle is bin/main and lib/*.so. The executable finds its libraries
# in ../lib, and it must keep the name `main`.
docker run --rm --platform linux/amd64 --user "$(id -u):$(id -g)" \
  --env HOME=/tmp --env PUB_CACHE=/pub-cache \
  --volume "$src:/src" --volume "$work/pub-cache:/pub-cache" \
  --workdir /src/packages/atode_server "$dart_image" \
  sh -c 'dart pub get --enforce-lockfile && dart build cli --target bin/main.dart --output /src/out'
mkdir -p "$context/bin" "$context/lib"
cp "$src/out/bundle/bin/main" "$context/bin/main"
cp "$src/out/bundle/lib/"*.so "$context/lib/"
cp "$server/config/production.yaml" "$context/config/production.yaml"
cp -R "$server/migrations" "$context/migrations"
cp "$server/lib/src/generated/protocol.yaml" "$context/lib/src/generated/protocol.yaml"
# The web app ships in the image and deploys with the server (M10-AC16).
ATODE_WEB_OUT="$context/web" scripts/web-build.sh
# The admin app ships in the same image, on the admin port (#13).
ATODE_ADMIN_OUT="$context/admin" scripts/admin-build.sh

docker build --platform linux/amd64 --file deploy/Dockerfile --tag "$tag" "$context"
image_id=$(docker image inspect --format '{{.Id}}' "$tag")

# The server runs as a non-root user, so every directory under /app must be
# open to others (x), and every file readable (r). Check the built image.
container=$(docker create --platform linux/amd64 "$tag")
listing=$(docker export "$container" | tar -tvf -)
docker rm "$container" >/dev/null
closed=$(printf '%s\n' "$listing" | awk '$NF ~ /^app\// && (($1 ~ /^d/ && substr($1, 10, 1) != "x") || substr($1, 8, 1) != "r") { print $1, $NF }')
if [ -n "$closed" ]; then
  echo "server-image.sh: these image paths cannot be entered or read by the non-root user:" >&2
  printf '%s\n' "$closed" >&2
  exit 1
fi
case $listing in
  *app/lib/libdartaotmain.so*) ;;
  *) echo "server-image.sh: the image has no app/lib/libdartaotmain.so." >&2; exit 1 ;;
esac
case $listing in
  *app/config/production.yaml*) ;;
  *) echo "server-image.sh: the image has no app/config/production.yaml." >&2; exit 1 ;;
esac
case $listing in
  *app/web/index.html*) ;;
  *) echo "server-image.sh: the image has no app/web/index.html." >&2; exit 1 ;;
esac
case $listing in
  *app/admin/index.html*) ;;
  *) echo "server-image.sh: the image has no app/admin/index.html." >&2; exit 1 ;;
esac

printf '%s\n' "$tag" >"$out/image-tag"
printf '%s\n' "$image_id" >"$out/image-id"
printf '%s\n' "$release" >"$out/release"
echo "Built $tag"
echo "Image ID: $image_id"
