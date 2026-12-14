#!/bin/sh
# Analyze the Flutter apps for `mise run verify` (GH-71). The root
# `dart analyze` skips them, so a change in a shared interface, such as a
# new method of AtodeApi, broke a fake in apps/desktop/test and only the
# release found it. This runs the analysis only, not the app tests:
# `mise run desktop:check` and `mise run mobile:check` run those.
#
# Each app uses the Flutter pin of its own mise.toml, never the PATH.
set -eu
root=$(git rev-parse --show-toplevel)
# A Git hook sets GIT_DIR and similar variables. Flutter reads its own
# version with git in its SDK folder, so with these variables it reads this
# repository, gets 0.0.0-unknown, and pub get fails.
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_COMMON_DIR GIT_PREFIX
export FLUTTER_SUPPRESS_ANALYTICS=true
export MISE_EXEC_AUTO_INSTALL=false
for app in apps/desktop apps/mobile; do
  echo "flutter-analyze.sh: $app"
  (
    cd "$root/$app"
    mise install --quiet http:flutter
    mise exec -- flutter --disable-analytics >/dev/null
    mise exec -- flutter pub get --enforce-lockfile --suppress-analytics >/dev/null
    mise exec -- flutter analyze --fatal-infos --suppress-analytics
  )
done
