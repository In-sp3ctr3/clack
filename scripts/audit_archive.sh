#!/usr/bin/env bash
set -euo pipefail

archive="${1:?usage: scripts/audit_archive.sh path/to/archive.zip}"

forbidden_regex='(^|/)(\.git/|\.DS_Store$|__MACOSX/|\.vercel($|/)|\.env($|[.])|site/dist($|/)|\.build($|/)|DerivedData($|/)|node_modules($|/)|.*\.app($|/)|.*\.dmg$|.*\.pkg$|.*\.xcarchive($|/))'

if zipinfo -1 "$archive" | grep -E "$forbidden_regex"; then
  echo "Archive contains forbidden generated/local/secret files: $archive" >&2
  exit 1
fi

echo "Archive clean: $archive"
