# shellcheck shell=sh
# Sourced by the deploy and evidence scripts (GH31-AC9): the public URL of
# the Atode server, and the ssh host of its exe.dev VM, in one place.
#
# ATODE_PUBLIC_URL overrides the public URL. ATODE_SMOKE_URL, its old name,
# still works. ATODE_DEPLOY_HOST overrides the ssh host. ssh stays on the VM
# name: atode.nakamadevs.com is a CNAME for HTTPS only (#31).
# ATODE_LEGACY_URL is the old public URL that smoke also checks; set it
# empty to skip those checks.
ATODE_PUBLIC_URL=${ATODE_PUBLIC_URL:-${ATODE_SMOKE_URL:-https://atode.nakamadevs.com}}
ATODE_PUBLIC_URL=${ATODE_PUBLIC_URL%/}
ATODE_DEPLOY_HOST=${ATODE_DEPLOY_HOST:-atode-hdd.exe.xyz}
ATODE_LEGACY_URL=${ATODE_LEGACY_URL-https://atode-hdd.exe.xyz}
ATODE_LEGACY_URL=${ATODE_LEGACY_URL%/}
export ATODE_PUBLIC_URL ATODE_DEPLOY_HOST ATODE_LEGACY_URL
