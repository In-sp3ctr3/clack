#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP_DIR="$(mktemp -d)"
BAD_ARCHIVE="/tmp/clack-bad-archive.zip"
CLEAN_ARCHIVE="/tmp/clack-clean-archive.zip"
SECRET_FIXTURE="$ROOT_DIR/untracked-secret-fixture.txt"
EXPORT_FIXTURE="$ROOT_DIR/untracked-export-fixture.txt"

cleanup() {
  rm -rf "$TMP_DIR" "$BAD_ARCHIVE" "$CLEAN_ARCHIVE" \
    "$ROOT_DIR/.DS_Store" "$ROOT_DIR/site/dist" "$ROOT_DIR/.vercel" "$ROOT_DIR/.build" \
    "$SECRET_FIXTURE" "$EXPORT_FIXTURE" /tmp/clack-should-not-export.zip
}
trap cleanup EXIT

cd "$ROOT_DIR"
rm -rf .DS_Store site/dist .vercel .build

touch .DS_Store
if ./scripts/check_repo_hygiene.sh --working-tree >/tmp/clack-hygiene-dsstore.out 2>&1; then
  echo "Expected working-tree hygiene to reject .DS_Store." >&2
  exit 1
fi
rm -f .DS_Store

mkdir -p site/dist
touch site/dist/index.html
if ./scripts/check_repo_hygiene.sh --working-tree >/tmp/clack-hygiene-sitedist.out 2>&1; then
  echo "Expected working-tree hygiene to reject site/dist." >&2
  exit 1
fi
rm -rf site/dist

mkdir -p .vercel
touch .vercel/.env.production.local
if ./scripts/check_repo_hygiene.sh --working-tree >/tmp/clack-hygiene-vercel.out 2>&1; then
  echo "Expected working-tree hygiene to reject .vercel and .env files." >&2
  exit 1
fi
rm -rf .vercel

mkdir -p .build
touch .build/foo.o
if ./scripts/check_repo_hygiene.sh --working-tree >/tmp/clack-hygiene-build.out 2>&1; then
  echo "Expected working-tree hygiene to reject .build." >&2
  exit 1
fi
rm -rf .build

mkdir -p "$TMP_DIR/bad/.vercel"
(cd "$TMP_DIR" && zip -qr "$BAD_ARCHIVE" bad)
if ./scripts/audit_archive.sh "$BAD_ARCHIVE" >/tmp/clack-bad-archive-audit.out 2>&1; then
  echo "Expected archive audit to reject forbidden local state." >&2
  exit 1
fi

mkdir -p "$TMP_DIR/clean"
printf 'clean archive\n' > "$TMP_DIR/clean/README.md"
(cd "$TMP_DIR" && zip -qr "$CLEAN_ARCHIVE" clean)
./scripts/audit_archive.sh "$CLEAN_ARCHIVE" >/dev/null

token_prefix="ghp_"
token_body="abcdefghijklmnopqrstuvwxyz1234567890"
printf 'token=%s%s\n' "$token_prefix" "$token_body" > "$SECRET_FIXTURE"
if ./scripts/check_secrets.sh >/tmp/clack-untracked-secret-scan.out 2>&1; then
  echo "Expected secret scan to reject untracked files with high-confidence tokens." >&2
  exit 1
fi
rm -f "$SECRET_FIXTURE"

printf 'untracked export guard\n' > "$EXPORT_FIXTURE"
if ./scripts/export_source.sh /tmp/clack-should-not-export.zip >/tmp/clack-export-untracked.out 2>&1; then
  echo "Expected export to reject untracked files." >&2
  exit 1
fi
rm -f "$EXPORT_FIXTURE"

echo "Release hygiene script tests passed."
