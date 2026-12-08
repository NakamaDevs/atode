#!/bin/sh
# Record GitHub deployments for the production environment (issue #15,
# REL-AC13 to REL-AC16). deploy.sh and rollback.sh call it.
#
#   github-deployment.sh check <commit>
#       Fails when GitHub does not have the commit.
#   github-deployment.sh create <commit> <task> <description> <release> <image> <image-id>
#       Creates the deployment and prints its id.
#   github-deployment.sh status <id> <state> <description>
#       Sets in_progress, success, failure, or error.
#
# gh uses its own login. No token goes into an argument or a body.
# ATODE_ENVIRONMENT_URL overrides the public URL from scripts/atode-hosts.sh.
# shellcheck source=/dev/null # scripts/atode-hosts.sh, read from this directory
. "$(dirname "$0")/atode-hosts.sh"
set -eu

environment=production
url=${ATODE_ENVIRONMENT_URL:-$ATODE_PUBLIC_URL}

fail() {
  echo "github-deployment.sh: $*" >&2
  exit 1
}

# The JSON bodies are written with printf, so every value must be plain.
plain() {
  case $1 in
    *[!A-Za-z0-9\ .:/_@+-]* | '') fail "refusing the value '$1': only letters, digits, and ' .:/_@+-' are allowed." ;;
  esac
}

commit_sha() {
  case $1 in
    *[!0-9a-f]*) fail "'$1' is not a full commit SHA." ;;
  esac
  [ "${#1}" -eq 40 ] || fail "'$1' is not a full commit SHA."
}

command=${1:-}
[ $# -gt 0 ] && shift
case $command in
  check)
    [ $# -eq 1 ] || fail "usage: check <commit>"
    commit_sha "$1"
    gh api "repos/{owner}/{repo}/commits/$1" --silent
    ;;
  create)
    [ $# -eq 6 ] || fail "usage: create <commit> <task> <description> <release> <image> <image-id>"
    commit_sha "$1"
    case $2 in deploy | deploy:rollback) ;; *) fail "unknown task '$2'." ;; esac
    for value in "$3" "$4" "$5" "$6"; do plain "$value"; done
    printf '{"ref":"%s","environment":"%s","task":"%s","description":"%s","auto_merge":false,"required_contexts":[],"production_environment":true,"transient_environment":false,"payload":{"release":"%s","image":"%s","imageId":"%s"}}\n' \
      "$1" "$environment" "$2" "$3" "$4" "$5" "$6" |
      gh api --method POST "repos/{owner}/{repo}/deployments" --input - --jq .id
    ;;
  status)
    [ $# -eq 3 ] || fail "usage: status <id> <state> <description>"
    case $1 in *[!0-9]* | '') fail "'$1' is not a deployment id." ;; esac
    case $2 in in_progress | success | failure | error) ;; *) fail "unknown state '$2'." ;; esac
    plain "$3"
    printf '{"state":"%s","environment":"%s","environment_url":"%s","description":"%s","auto_inactive":true}\n' \
      "$2" "$environment" "$url" "$3" |
      gh api --method POST "repos/{owner}/{repo}/deployments/$1/statuses" --input - --silent
    ;;
  *)
    fail "usage: github-deployment.sh check|create|status ..."
    ;;
esac
