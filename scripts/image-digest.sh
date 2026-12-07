#!/bin/sh
# Print the OCI manifest digest of an image archive that `docker save` wrote.
#
# Usage: image-digest.sh <image.tar.gz>
#
# Docker on the VM uses the containerd image store, where the image ID after
# `docker load` is this manifest digest, not the config digest that the
# classic store (OrbStack on the Mac) reports. deploy/install-exe.sh compares
# the loaded image ID with it. release.env records it as ATODE_IMAGE_ID, and
# the server-v* release notes name the image by it.
set -eu
archive=${1:?Usage: image-digest.sh <image.tar.gz>}
digests=$(tar -xzOf "$archive" index.json | grep -o '"digest":"sha256:[0-9a-f]\{64\}"' | sed 's/"digest":"\(.*\)"/\1/')
count=$(printf '%s\n' "$digests" | grep -c '^sha256:' || true)
if [ "$count" -ne 1 ]; then
  echo "image-digest.sh: $archive must have exactly one manifest in index.json, not $count." >&2
  exit 1
fi
printf '%s\n' "$digests"
