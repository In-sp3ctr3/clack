#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT_PATH="${1:-/tmp/clack-source-clean.zip}"

cd "$ROOT_DIR"
mkdir -p "$(dirname "$OUT_PATH")"

if ! git diff --quiet; then
  echo "Refusing to export: working tree has unstaged changes." >&2
  git diff --name-only >&2
  exit 1
fi

if ! git diff --cached --quiet; then
  echo "Refusing to export: index has staged but uncommitted changes." >&2
  git diff --cached --name-only >&2
  exit 1
fi

untracked="$(git ls-files --others --exclude-standard)"
if [[ -n "$untracked" ]]; then
  echo "Refusing to export: untracked files would be omitted by git archive:" >&2
  echo "$untracked" >&2
  exit 1
fi

./scripts/check_repo_hygiene.sh --working-tree
./scripts/check_secrets.sh

git archive --format zip --output "$OUT_PATH" HEAD
./scripts/audit_archive.sh "$OUT_PATH" >&2
echo "$OUT_PATH"
