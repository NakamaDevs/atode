#!/bin/sh
# Deploy the Atode server to its exe.dev VM (M7-AC7).
#
# Run it from the owner's Mac with `mise run deploy`. It builds the image
# for linux/amd64 (scripts/server-image.sh), bundles it with the Compose
# file and the VM scripts, uploads the bundle over ssh, and runs
# deploy/install-exe.sh on the VM. The release name is
# <server version>-<12-character commit>, so it refuses a worktree with
# uncommitted changes: a release must name the code it holds.
#
# Each deploy records a GitHub deployment for the production environment
# (#15, REL-AC13, REL-AC14): in_progress before the upload, then success or
# failure. GitHub must have the commit, so push it first.
#
# scripts/atode-hosts.sh sets the public URL and the ssh host.
# shellcheck source=/dev/null # scripts/atode-hosts.sh, read from this directory
. "$(dirname "$0")/atode-hosts.sh"
set -eu
cd "$(git rev-parse --show-toplevel)"

if [ -n "$(git status --porcelain)" ]; then
  echo "deploy.sh: the worktree has uncommitted changes. Commit them first, so the release names its code." >&2
  exit 1
fi

sh scripts/dart-packages-check.sh

host=$ATODE_DEPLOY_HOST
commit=$(git rev-parse HEAD)
ATODE_ENVIRONMENT_URL=$ATODE_PUBLIC_URL
export ATODE_ENVIRONMENT_URL

if ! scripts/github-deployment.sh check "$commit"; then
  echo "deploy.sh: GitHub does not have commit $commit. push the commit first, so the deployment record names it." >&2
  exit 1
fi

scripts/server-image.sh
release=$(cat build/server/release)
tag=$(cat build/server/image-tag)

bundle=build/server/bundle
rm -rf "$bundle"
mkdir -p "$bundle"
cp deploy/compose.yaml deploy/compose.replication.yaml deploy/install-exe.sh deploy/backup.sh deploy/owner.env "$bundle/"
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

# The deployment record. From here on, any exit sets its final status.
deployment=$(scripts/github-deployment.sh create "$commit" deploy "Deploy $release" "$release" "$tag" "$image_id")
interrupted=no
finish() {
  code=$?
  trap - EXIT
  if [ "$interrupted" = yes ]; then
    # ssh has no terminal, so the VM can go on after a local interrupt.
    state=error description="Interrupted. The VM state is unknown: check current on the VM."
  elif [ "$code" -eq 0 ]; then
    state=success description="Deployed $release"
  else
    state=failure description="Deploy of $release failed. See the deploy output."
  fi
  if ! scripts/github-deployment.sh status "$deployment" "$state" "$description"; then
    echo "deploy.sh: could not set GitHub deployment $deployment to $state. Set it by hand (docs/deployment.md)." >&2
    [ "$code" -eq 0 ] && code=1
  fi
  exit "$code"
}
trap finish EXIT
trap 'interrupted=yes; exit 130' INT TERM HUP
if ! scripts/github-deployment.sh status "$deployment" in_progress "Deploying $release"; then
  echo "deploy.sh: could not set GitHub deployment $deployment to in_progress. Nothing was uploaded." >&2
  exit 1
fi

echo "Uploading $release to $host"
# shellcheck disable=SC2029 # $release is expanded here on purpose.
ssh "$host" "rm -rf atode/incoming/$release && mkdir -p atode/incoming/$release"
# shellcheck disable=SC2029
COPYFILE_DISABLE=1 tar --no-xattrs -C "$bundle" -cf - . | ssh "$host" "tar -xf - -C atode/incoming/$release"
# shellcheck disable=SC2029
ssh "$host" "cd atode/incoming/$release && sh ./install-exe.sh"
echo "Deployed $release to $ATODE_ENVIRONMENT_URL (image $image_id, GitHub deployment $deployment)."
