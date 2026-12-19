#!/bin/sh
# Refuse a build when this worktree has no resolved Dart packages.
#
# Dart looks for .dart_tool/package_config.json in the folder and then in
# each parent folder. The worktrees are inside the main checkout
# (.worktrees/<name>), so without its own file a worktree silently compiles
# with the packages of the main checkout: another commit. The build scripts
# and scripts/deploy.sh run this from the root of the repository.
set -eu
if [ ! -s .dart_tool/package_config.json ]; then
  echo "$(pwd) has no .dart_tool/package_config.json, so Dart would use the packages of another checkout. Run: mise run dart:get" >&2
  exit 1
fi
