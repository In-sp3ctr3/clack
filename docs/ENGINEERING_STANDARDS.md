# Engineering Standards

Clack is a small privacy-sensitive macOS app. Keep the codebase direct, reviewable, and easy to audit.

## Source Size

- Keep Swift source files under 2,500 lines.
- Split files by responsibility when a file approaches the limit.
- Do not create catch-all utility files for unrelated behavior.
- Run the file-size gate before release-sensitive work:

```sh
./scripts/check_file_sizes.sh
```

## Privacy-First Changes

- Clipboard text must be scanned locally before persistence when auto-redaction is enabled.
- Redacted-only storage must replace detected sensitive text before it is written to history.
- Known sensitive originals must not be displayed or restored by default.
- Images and screenshots are not OCR-redacted in V1. Do not claim otherwise.
- File URL clips must not read or store file contents by default.
- Logs, tests, screenshots, and fixtures must not include real clipboard contents or real secrets.

## Repository Hygiene

Never track local, generated, secret, or distribution artifacts such as:

- `.DS_Store`
- `__MACOSX/`
- `.vercel/`
- `.env` or `.env.*`
- `.build/`
- `DerivedData/`
- `node_modules/`
- `site/dist/`
- `.app`, `.dmg`, `.pkg`, `.xcarchive`, or ad hoc `.zip` exports

Run the working-tree hygiene gate before packaging or source export:

```sh
./scripts/check_repo_hygiene.sh --working-tree
./scripts/test_release_hygiene.sh
```

## Source Exports

Use the export script instead of manually zipping the working directory:

```sh
./scripts/export_source.sh /tmp/clack-source-clean.zip
```

The clean export path requires a clean git worktree and uses `git archive HEAD`.
Commit intended source changes before exporting so the archive cannot omit untracked V1 work.

## Review Expectations

- Prefer the smallest coherent implementation that satisfies the documented behavior.
- Add or update tests for privacy, persistence, migration, restore, and release-hygiene changes.
- Update README, privacy, release, roadmap, and changelog docs when behavior changes.
- Treat privacy regressions as release blockers.
