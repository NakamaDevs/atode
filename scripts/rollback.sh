#!/bin/sh
# Roll the server back to a release that is still on the VM (issue #15,
# REL-AC15). Run it from the owner's Mac:
#
#   mise run rollback -- 0.1.0-6847c117f475
#
# It reads releases/<release>/release.json on the VM, records a GitHub
# deployment (task deploy:rollback) for the release's commit, and runs
# deploy/rollback-exe.sh on the VM. That points current at the release,
# starts it, and waits until the API answers. A rollback does not undo a
# database migration: see "Roll back" in docs/deployment.md.
#
# scripts/atode-hosts.sh sets the public URL and the ssh host.
# shellcheck source=/dev/null # scripts/atode-hosts.sh, read from this directory
. "$(dirname "$0")/atode-hosts.sh"
set -eu
cd "$(git rev-parse --show-toplevel)"

fail() {
  echo "rollback.sh: $*" >&2
  exit 1
}

release=${1:-}
case $release in
  [0-9]*.[0-9]*.[0-9]*-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]) ;;
  *) fail "usage: mise run rollback -- <version>-<12-character commit>, for example 0.1.0-6847c117f475." ;;
esac
case $release in *[!0-9a-f.-]*) fail "'$release' is not a release name." ;; esac

host=$ATODE_DEPLOY_HOST
ATODE_ENVIRONMENT_URL=$ATODE_PUBLIC_URL
export ATODE_ENVIRONMENT_URL

# One ssh call: the current link, then the release record.
# shellcheck disable=SC2029 # $release is checked above and expanded here on purpose.
if ! answer=$(ssh "$host" "readlink atode/current; cat atode/releases/$release/release.json"); then
  fail "release $release is not on the VM (or ssh failed). List them with: ssh $host ls atode/releases"
fi
current=$(printf '%s\n' "$answer" | sed -n 1p)
record=$(printf '%s\n' "$answer" | sed 1d)
[ "${current##*/}" != "$release" ] || fail "release $release is the current release already."

field() {
  printf '%s\n' "$record" | sed -n "s/.*\"$1\": *\"\\([^\"]*\\)\".*/\\1/p" | head -n 1
}
commit=$(field commit)
image=$(field image)
image_id=$(field imageId)
[ -n "$commit" ] && [ -n "$image" ] && [ -n "$image_id" ] ||
  fail "releases/$release/release.json on the VM has no commit, image, or imageId."

scripts/github-deployment.sh check "$commit" ||
  fail "GitHub does not have commit $commit of release $release."
deployment=$(scripts/github-deployment.sh create "$commit" deploy:rollback "Roll back to $release" "$release" "$image" "$image_id")
interrupted=no
finish() {
  code=$?
  trap - EXIT
  if [ "$interrupted" = yes ]; then
    # ssh has no terminal, so the VM can go on after a local interrupt.
    state=error description="Interrupted. The VM state is unknown: check current on the VM."
  elif [ "$code" -eq 0 ]; then
    state=success description="Rolled back to $release"
  else
    state=failure description="Rollback to $release failed. See the rollback output."
  fi
  if ! scripts/github-deployment.sh status "$deployment" "$state" "$description"; then
    echo "rollback.sh: could not set GitHub deployment $deployment to $state." >&2
    [ "$code" -eq 0 ] && code=1
  fi
  exit "$code"
}
trap finish EXIT
trap 'interrupted=yes; exit 130' INT TERM HUP
scripts/github-deployment.sh status "$deployment" in_progress "Rolling back to $release" ||
  fail "could not set GitHub deployment $deployment to in_progress. Nothing changed on the VM."

# shellcheck disable=SC2029
ssh "$host" "sh -s -- $release" <deploy/rollback-exe.sh
echo "Rolled back to $release at $ATODE_ENVIRONMENT_URL (GitHub deployment $deployment)."
