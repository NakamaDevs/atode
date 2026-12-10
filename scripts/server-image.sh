#!/bin/sh
# Build the Atode server image for linux/amd64 (M7-AC1).
#
# Compiles the server with the pinned Dart SDK for linux/amd64, builds the
# web app (M10), copies the files the image needs into
# build/server/context/, and builds deploy/Dockerfile there. The Dockerfile has no RUN step, so the build needs
# no emulation on an Apple Silicon Mac.
#
# Writes the image tag to build/server/image-tag and the local image ID to
# build/server/image-id, and prints both. The local ID is the config digest
# of the classic image store (OrbStack), for information only. The deploy
# checks the OCI manifest digest instead (scripts/image-digest.sh), because
# that is the image ID on the VM.
set -eu
cd "$(git rev-parse --show-toplevel)"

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

dart compile exe "$server/bin/main.dart" --target-os linux --target-arch x64 \
  --output "$context/atode_server"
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
