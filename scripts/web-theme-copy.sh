#!/bin/sh
# Copy the web theme next to a built page (GH-65): atode.css, and the three
# Inter files that it names with the license of Inter, to <out>/fonts/.
# scripts/web-build.sh and scripts/admin-build.sh call it.
set -eu
if [ $# -ne 1 ]; then
  echo "web-theme-copy.sh: give the output directory." >&2
  exit 2
fi
out=$1
cd "$(git rev-parse --show-toplevel)"
theme=packages/atode_web_theme/atode.css
fonts=packages/atode_theme/fonts
for needed in "$theme" "$fonts/Inter-Regular.ttf" "$fonts/Inter-Medium.ttf" "$fonts/Inter-SemiBold.ttf" "$fonts/OFL.txt"; do
  if [ ! -s "$needed" ]; then
    echo "web-theme-copy.sh: $needed is missing or empty." >&2
    exit 1
  fi
done
mkdir -p "$out/fonts"
cp "$theme" "$out/"
cp "$fonts/Inter-Regular.ttf" "$fonts/Inter-Medium.ttf" "$fonts/Inter-SemiBold.ttf" "$fonts/OFL.txt" "$out/fonts/"
