# Contributing to Clack

Thanks for helping make Clack better. This project is intentionally small, but the workflow should still feel professional and predictable.

## Ground Rules

- Be kind and direct.
- Keep changes focused.
- Prefer small pull requests over broad rewrites.
- Include screenshots or recordings for UI changes.
- Do not include real secrets, passwords, tokens, private clipboard data, or personal user content in issues, tests, fixtures, or screenshots.

## Local Development

Clone the project, install a recent Xcode or Swift toolchain, then work from a short-lived branch.

Run the core checks:

```sh
swift run ClackCoreChecks
```

Run repository hygiene checks before release-sensitive work:

```sh
./scripts/check_repo_hygiene.sh --working-tree
./scripts/check_secrets.sh
./scripts/check_file_sizes.sh
./scripts/test_release_hygiene.sh
```

Build a local app bundle:

```sh
./scripts/build_app.sh
open .build/apple/Clack.app
```

Package a local DMG when validating release behavior:

```sh
./scripts/package_dmg.sh
open .build/apple/Clack.dmg
```

## Branching

The default branch is `main`.

Use short-lived branches for work:

- `feature/<short-name>` for new behavior.
- `fix/<short-name>` for bug fixes.
- `docs/<short-name>` for documentation.
- `chore/<short-name>` for maintenance.

Maintainers may also use `codex/<short-name>` for assisted maintenance work.

## Pull Requests

1. Open an issue first for larger changes.
2. Branch from the latest `main`.
3. Keep the PR scoped to one idea.
4. Keep the diff small enough to review in one sitting.
5. Fill out the pull request template with a short, specific brief.
6. Make sure CI passes.
7. Include screenshots or a short recording for UI changes.
8. Wait for review before merging unless you are doing an approved maintainer-only housekeeping change.

## PR Size

Default limits:

- No more than 12 changed files.
- No more than 400 changed lines.
- No unrelated cleanup mixed into feature work.
- No drive-by formatting unless the PR is only formatting.

If a PR needs to be larger, explain why in the PR body and ask a maintainer to add `size: approved`.

Good PR shape:

- One behavior change.
- One bug fix.
- One UI slice.
- One documentation update.
- One maintenance task.

Split the rest.

## PR Briefs

Keep the PR body plain and useful. A good brief says:

- what changed,
- why it changed,
- how it was checked,
- anything intentionally left out.

Avoid padded summaries, generic claims, and long checklists that do not add context.

## Commit Style

Use clear, sentence-style commit messages. Each commit should have one reason to exist. Conventional commit prefixes are welcome but not required:

- `feat: add clipboard history storage`
- `fix: avoid saving duplicate clipboard item`
- `docs: explain release process`

Commit guidelines:

- Keep subject lines under 72 characters.
- Prefer 1-5 commits per PR.
- Use the body only when the reason is not obvious from the diff.
- Do not use vague messages like `updates`, `changes`, or `fix stuff`.

## Testing

Run `swift run ClackCoreChecks` before opening a pull request. For app or packaging changes, also run `./scripts/build_app.sh`. For release changes, run `./scripts/package_dmg.sh` when practical and use `./scripts/export_source.sh` for source archives.

The repository hygiene workflow also verifies that required project files are present, merge conflict markers are not committed, generated or local artifacts are not tracked, and Swift files stay below the project size limit.

## Documentation

Update docs in the same pull request when behavior changes. In particular:

- Update `README.md` for user-facing features, install instructions, or project status.
- Update `CHANGELOG.md` for notable user-facing changes.
- Update `docs/PRIVACY_MODEL.md` for storage, metadata, diagnostics, or clipboard handling changes.
- Update `docs/RELEASE_PROCESS.md` for packaging, signing, notarization, or distribution changes.
- Update `docs/ENGINEERING_STANDARDS.md` when repository hygiene, source export, or privacy gates change.

## Security and Privacy

Clipboard tools can expose sensitive data if handled carelessly. Treat privacy bugs as security bugs. See [SECURITY.md](SECURITY.md) for reporting instructions.

Clack scans text locally before storing it when auto-redaction is enabled. Images and screenshots are not OCR-redacted in V1, so do not use real screenshots or image-based secrets in tests, fixtures, or issue reports.

See [docs/ENGINEERING_STANDARDS.md](docs/ENGINEERING_STANDARDS.md) for source-size, privacy, hygiene, and export standards.
