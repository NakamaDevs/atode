#!/bin/sh
# GH30-AC19: install the .deb of the desktop app in a fresh Ubuntu 24.04
# container with apt, and start it with --self-check under xvfb-run
# (GH30-AC16). Needs Docker. scripts/desktop-build.sh linux runs it when
# Docker is there; the release job of the desktop app has Docker.
#
#   desktop-install-check.sh <folder with atode-desktop_<version>_amd64.deb>
set -eu
dir=${1:-build/desktop}
# Ubuntu 24.04, linux/amd64, by digest (created 2026-11-20, pulled
# 2026-12-12).
image=ubuntu@sha256:b7521181b30c566b297c6b60a0a59124213353c05552c67c76285ffef2866486
set -- "$dir"/atode-desktop_*_amd64.deb
if [ ! -f "$1" ] || [ "$#" -ne 1 ]; then
  echo "desktop-install-check.sh: $dir must hold exactly one atode-desktop_*_amd64.deb." >&2
  exit 1
fi
deb=$(basename "$1")
folder=$(cd "$dir" && pwd)
# shellcheck disable=SC2016 # The container's shell expands these, not this one.
inner='set -eu
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq >/dev/null
apt-get install -y -qq --no-install-recommends "/pkg/$DEB" xvfb xauth >/dev/null
echo "installed: $(dpkg-query -W -f="\${Package} \${Version}" atode-desktop)"
echo "depends:   $(dpkg-query -W -f="\${Depends}" atode-desktop)"
command -v atode-desktop
test -f /usr/share/applications/atode-desktop.desktop
/opt/atode-desktop/bin/atode --version
mkdir -p /tmp/atode-home
ATODE_HOME=/tmp/atode-home xvfb-run -a atode-desktop --self-check'
docker run --rm --platform linux/amd64 -e DEB="$deb" \
  -v "$folder:/pkg:ro" "$image" sh -c "$inner"
