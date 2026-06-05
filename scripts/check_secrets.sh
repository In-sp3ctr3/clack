#!/usr/bin/env bash
set -euo pipefail

patterns=(
  'BEGIN [A-Z ]*PRIVATE KEY'
  'AKIA[0-9A-Z]{16}'
  'ASIA[0-9A-Z]{16}'
  'github_pat_[A-Za-z0-9_]+'
  'gh[pousr]_[A-Za-z0-9_]+'
  'xox[baprs]-[A-Za-z0-9-]+'
  'sk_live_[A-Za-z0-9_]+'
  'VERCEL_OIDC_TOKEN='
)

failed=0

is_allowed_secret_match() {
  local match="$1"

  case "$match" in
    Sources/ClackCore/Redaction/RedactionEngine.swift:*'pattern: #'*'BEGIN OPENSSH PRIVATE KEY'*)
      return 0
      ;;
  esac

  return 1
}

for pattern in "${patterns[@]}"; do
  pattern_failed=0
  while IFS= read -r match; do
    [[ -n "$match" ]] || continue
    if is_allowed_secret_match "$match"; then
      continue
    fi
    echo "$match"
    pattern_failed=1
  done < <(git grep --untracked -nE "$pattern" -- . ':!*.md' ':!Tests/**' ':!scripts/check_secrets.sh' || true)

  if (( pattern_failed != 0 )); then
    echo "Potential secret pattern found: $pattern" >&2
    failed=1
  fi
done

exit "$failed"
