#!/bin/sh
# Run ShellCheck on every shell script in the repository.
#
# A shell script is any tracked *.sh file, or any tracked file whose first line
# is a sh or bash shebang. git ls-files keeps .dart_tool/ and build/ out.
set -eu

cd "$(git rev-parse --show-toplevel)"

is_shell_script() {
  case $1 in
    *.sh) return 0 ;;
  esac
  first=$(head -n 1 "$1" 2>/dev/null || true)
  case $first in
    '#!'*/sh | '#!'*/sh\ * | '#!'*/bash | '#!'*/bash\ * | '#!'*'env sh'* | '#!'*'env bash'*) return 0 ;;
  esac
  return 1
}

checked=0
failed=0
list=$(mktemp)
trap 'rm -f "$list"' EXIT
git ls-files >"$list"
while IFS= read -r file; do
  [ -f "$file" ] || continue
  is_shell_script "$file" || continue
  checked=$((checked + 1))
  shellcheck --severity=style -- "$file" || failed=$((failed + 1))
done <"$list"

echo "ShellCheck: $checked script(s), $failed with findings."
[ "$failed" -eq 0 ]
