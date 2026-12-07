#!/bin/sh
# Deploy the Atode server to the exe.dev VM atode-hdd (M7-AC7).
#
# Run it from the owner's Mac with `mise run deploy`. It builds the image
# for linux/amd64 (scripts/server-image.sh), bundles it with the Compose
# file and the VM scripts, uploads the bundle over ssh, and runs
# deploy/install-exe.sh on the VM. The release name is
# <server version>-<12-character commit>, so it refuses a worktree with
# uncommitted changes: a release must name the code it holds.
#
# ATODE_DEPLOY_HOST overrides the ssh host (default atode-hdd.exe.xyz).
set -eu
cd "$(git rev-parse --show-toplevel)"

if [ -n "$(git status --porcelain)" ]; then
  echo "deploy.sh: the worktree has uncommitted changes. Commit them first, so the release names its code." >&2
  exit 1
fi

host=${ATODE_DEPLOY_HOST:-atode-hdd.exe.xyz}
commit=$(git rev-parse HEAD)

scripts/server-image.sh
release=$(cat build/server/release)
tag=$(cat build/server/image-tag)

bundle=build/server/bundle
rm -rf "$bundle"
mkdir -p "$bundle"
cp deploy/compose.yaml deploy/install-exe.sh deploy/backup.sh deploy/owner.env "$bundle/"
docker save --output "$bundle/image.tar" "$tag"
gzip -n "$bundle/image.tar"
# The OCI manifest digest: the image ID after docker load on the VM.
image_id=$(scripts/image-digest.sh "$bundle/image.tar.gz")
printf 'ATODE_RELEASE=%s\nATODE_IMAGE=%s\nATODE_IMAGE_ID=%s\n' "$release" "$tag" "$image_id" >"$bundle/release.env"
printf 'ATODE_IMAGE=%s\n' "$tag" >"$bundle/.env"
cat >"$bundle/release.json" <<EOF
{
  "release": "$release",
  "commit": "$commit",
  "image": "$tag",
  "imageId": "$image_id",
  "builtAt": "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
}
EOF

echo "Uploading $release to $host"
# shellcheck disable=SC2029 # $release is expanded here on purpose.
ssh "$host" "rm -rf atode/incoming/$release && mkdir -p atode/incoming/$release"
# shellcheck disable=SC2029
COPYFILE_DISABLE=1 tar --no-xattrs -C "$bundle" -cf - . | ssh "$host" "tar -xf - -C atode/incoming/$release"
# shellcheck disable=SC2029
ssh "$host" "cd atode/incoming/$release && sh ./install-exe.sh"
echo "Deployed $release to https://${host%%.*}.exe.xyz (image $image_id)."
