#!/bin/sh
# Run the M5 E2E against the deployed server (M7-AC11).
#
# Reads the API token over ssh into ATODE_E2E_TOKEN, an environment variable
# of the E2E run only, and runs scripts/e2e.sh with ATODE_E2E_SERVER_URL set.
# The harness stops and starts the server service over ssh for the offline
# check, and deletes the links the run saved. The output goes to
# <evidence>/e2e-deployed-output.txt. Last, it fails when any evidence file
# holds the token (M7-AC10). The token is never printed.
#
# scripts/atode-hosts.sh sets the public URL and the ssh host.
# ATODE_EVIDENCE_DIR (default
# build/evidence), and ATODE_E2E_SCRIPT (default scripts/e2e.sh) exist for
# the tests.
# shellcheck source=/dev/null # scripts/atode-hosts.sh, read from this directory
. "$(dirname "$0")/atode-hosts.sh"
set -eu
cd "$(git rev-parse --show-toplevel 2>/dev/null || pwd)"

host=$ATODE_DEPLOY_HOST
evidence=${ATODE_EVIDENCE_DIR:-build/evidence}
e2e=${ATODE_E2E_SCRIPT:-scripts/e2e.sh}
mkdir -p "$evidence"
out=$evidence/e2e-deployed-output.txt

token=$(ssh "$host" cat atode/shared/api-token)
case $token in
  ????????????????????????????????*) ;;
  *) echo "e2e-deployed.sh: could not read the API token from $host." >&2; exit 1 ;;
esac

set +e
ATODE_E2E_TOKEN=$token ATODE_E2E_SERVER_URL="$ATODE_PUBLIC_URL/" \
  ATODE_E2E_SSH_HOST=$host ATODE_E2E_OUTPUT=$out "$e2e"
status=$?
set -e

leaks=$(grep -rlF -- "$token" "$evidence" 2>/dev/null || true)
unset token
if [ -z "$leaks" ]; then
  line="PASS no evidence file holds the token"
else
  line="FAIL an evidence file holds the token: $(printf '%s\n' "$leaks" | sed 's|.*/||' | tr '\n' ' ' | sed 's/ $//')"
  status=1
fi
printf '%s\n' "$line" | tee -a "$out"
exit "$status"
