#!/bin/sh
# Copy stdin to stdout with every copy of $ATODE_REDACT replaced by
# <redacted>. The secret comes from the environment, never from an argument,
# so it is not in the process list. With ATODE_REDACT empty, the text passes
# through unchanged. Used by scripts/e2e.sh (M7-AC10).
exec awk 'BEGIN { t = ENVIRON["ATODE_REDACT"] }
{
  if (t == "") { print; next }
  out = ""; s = $0
  while ((i = index(s, t)) > 0) {
    out = out substr(s, 1, i - 1) "<redacted>"
    s = substr(s, i + length(t))
  }
  print out s
}'
