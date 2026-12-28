#!/bin/sh
# The credentials of the store jobs in release.yml (#158, #67). The secrets
# come from the environment, under the names of the repository secrets. This
# script never prints a value.
#
#   release-credentials.sh check <macos|android>   fail and name each missing secret
#   release-credentials.sh write <macos|android>   write the files, mode 600, to a new
#                                                  folder in $RUNNER_TEMP, and give their
#                                                  paths to the next steps in $GITHUB_ENV
#   release-credentials.sh delete                  delete the folder, and the keychain that
#                                                  a stopped lane left in it
#
# `write` also sets TMPDIR to the folder. So `delete` removes the temporary
# copies of fastlane too.
set -eu

fail() {
  echo "::error::$1"
  exit 1
}

secrets_of() {
  case $1 in
    macos) echo "APPLE_DEVELOPER_ID_P12 APPLE_DEVELOPER_ID_P12_PASSWORD APP_STORE_CONNECT_KEY_P8 APP_STORE_CONNECT_KEY_ID APP_STORE_CONNECT_ISSUER_ID" ;;
    android) echo "ANDROID_UPLOAD_KEYSTORE_P12 ANDROID_UPLOAD_KEYSTORE_PASSWORD PLAY_SERVICE_ACCOUNT_JSON" ;;
    *) fail "release-credentials.sh: give macos or android." ;;
  esac
}

check() {
  names=$(secrets_of "$1")
  missing=
  for name in $names; do
    eval "value=\${$name:-}"
    [ -n "$value" ] || missing="${missing:+$missing, }$name"
  done
  [ -z "$missing" ] || fail "Missing repository secrets: $missing. The owner adds them: docs/releasing.md#store-secrets"
}

# from_base64 <secret name> <value> <file>
from_base64() {
  printf '%s' "$2" | base64 -d >"$3" 2>/dev/null || fail "$1 is not base64."
  [ -s "$3" ] || fail "$1 is not base64."
}

give() {
  echo "$1=$2" >>"$GITHUB_ENV"
}

case ${1:-} in
  check) check "${2:-}" ;;
  write)
    check "${2:-}"
    umask 077
    dir=$(mktemp -d "$RUNNER_TEMP/credentials.XXXXXX")
    give ATODE_CREDENTIALS_DIR "$dir"
    give TMPDIR "$dir"
    if [ "$2" = macos ]; then
      from_base64 APPLE_DEVELOPER_ID_P12 "$APPLE_DEVELOPER_ID_P12" "$dir/developer-id.p12"
      printf '%s\n' "$APP_STORE_CONNECT_KEY_P8" >"$dir/AuthKey.p8"
      give ATODE_DEVELOPER_ID_P12 "$dir/developer-id.p12"
      give ASC_KEY_PATH "$dir/AuthKey.p8"
    else
      from_base64 ANDROID_UPLOAD_KEYSTORE_P12 "$ANDROID_UPLOAD_KEYSTORE_P12" "$dir/upload.p12"
      printf '%s\n' "$PLAY_SERVICE_ACCOUNT_JSON" >"$dir/play.json"
      give ATODE_ANDROID_KEYSTORE "$dir/upload.p12"
      give ATODE_PLAY_JSON_KEY_FILE "$dir/play.json"
    fi
    ;;
  delete)
    dir=${ATODE_CREDENTIALS_DIR:-}
    [ -n "$dir" ] || exit 0
    case $dir in
      "$RUNNER_TEMP"/credentials.*) ;;
      *) fail "ATODE_CREDENTIALS_DIR is not a folder of this script." ;;
    esac
    find "$dir" -name '*.keychain-db' -exec security delete-keychain {} \; 2>/dev/null || true
    rm -rf "$dir"
    give TMPDIR "$RUNNER_TEMP"
    ;;
  *) fail "release-credentials.sh: give check, write, or delete." ;;
esac
