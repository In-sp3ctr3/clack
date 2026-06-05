#!/usr/bin/env bash
set -euo pipefail

mode="${1:-}"

forbidden_tracked_regex='(^|/)(\.DS_Store|__MACOSX($|/)|\.vercel($|/)|\.env($|\.)|node_modules($|/)|DerivedData($|/)|\.build($|/)|site/dist($|/))'
forbidden_working_tree_find=(
  -name '.DS_Store'
  -o -name '__MACOSX'
  -o -path './__MACOSX/*'
  -o -path './.vercel'
  -o -path './.vercel/*'
  -o -name '.env'
  -o -name '.env.*'
  -o -path './.build'
  -o -path './.build/*'
  -o -path './DerivedData'
  -o -path './DerivedData/*'
  -o -name 'node_modules'
  -o -path '*/node_modules/*'
  -o -path './site/dist'
  -o -path './site/dist/*'
)

failed=0

if git ls-files | grep -E "$forbidden_tracked_regex"; then
  echo "Forbidden generated/local/secret files are tracked." >&2
  failed=1
fi

if [[ "$mode" == "--working-tree" ]]; then
  if find . \
    -path './.git' -prune -o \
    \( "${forbidden_working_tree_find[@]}" \) \
    -print | grep .; then
    failed=1
  fi

  if (( failed != 0 )); then
    echo "Forbidden generated/local/secret files exist in the working tree." >&2
  fi
fi

exit "$failed"
