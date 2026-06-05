#!/usr/bin/env bash
set -euo pipefail

limit=2500
failed=0

while IFS= read -r -d '' file; do
  lines="$(wc -l < "$file" | tr -d ' ')"
  if (( lines > limit )); then
    echo "$file has $lines lines; limit is $limit" >&2
    failed=1
  fi
done < <(find Sources Tests -name '*.swift' -print0)

exit "$failed"
