#!/bin/sh
# Check the Linux token vault of the atode CLI against a real Secret
# Service (GH34-AC6, GH34-AC7). Local only: it needs Docker.
#
# Compiles packages/atode_cli/tool/vault_probe.dart for Linux and runs it
# in a Debian container two times: under dbus-run-session with an unlocked
# GNOME Keyring, where it stores, reads, replaces, and deletes a synthetic
# token through secret-tool; and with no D-Bus session, where the store
# must fail with a message that names ATODE_TOKEN.
# Writes the output to build/evidence/cli-secret-service-output.txt.
set -eu
cd "$(git rev-parse --show-toplevel)"
sh scripts/dart-packages-check.sh
# Debian 13 "trixie" slim, by digest (pulled 2026-12-09).
image=debian@sha256:a64d9dbf633e2a2503afac76be521dc25d9b5765150b30d31a3914d4ae969cab
case "$(uname -m)" in
  arm64 | aarch64) arch=arm64 ;;
  *) arch=x64 ;;
esac
mkdir -p build/evidence
out=build/evidence/cli-secret-service-output.txt
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
dart compile exe --target-os linux --target-arch "$arch" \
  --output "$work/vault_probe" packages/atode_cli/tool/vault_probe.dart >/dev/null
# The keyring password unlocks an empty keyring that lives only in this
# container. It guards nothing.
# shellcheck disable=SC2016 # The container's shell expands these, not this one.
inner='set -eu
apt-get update -qq >/dev/null
DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends \
  dbus dbus-daemon gnome-keyring libsecret-tools >/dev/null 2>&1
echo "secret-tool: $(dpkg-query -W -f="\${Version}" libsecret-tools)"
echo "gnome-keyring: $(dpkg-query -W -f="\${Version}" gnome-keyring)"
echo
echo "With GNOME Keyring under dbus-run-session:"
dbus-run-session -- sh -c "
  printf probe-keyring | gnome-keyring-daemon --unlock --components=secrets >/dev/null 2>&1
  /probe/vault_probe
"
echo
echo "With no D-Bus session:"
env -u DBUS_SESSION_BUS_ADDRESS /probe/vault_probe --expect-no-store'
{
  echo "Atode CLI Secret Service check"
  echo "date:   $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "commit: $(git rev-parse HEAD)$(git diff --quiet HEAD || echo ' (with local changes)')"
  echo "image:  $image (linux/$arch)"
  echo
} >"$out"
status=0
docker run --rm --volume "$work:/probe:ro" "$image" sh -c "$inner" >>"$out" 2>&1 || status=$?
cat "$out"
if [ "$status" -ne 0 ] || grep -q '^FAIL' "$out"; then
  echo "cli-secret-service-check.sh: the check failed." >&2
  exit 1
fi
