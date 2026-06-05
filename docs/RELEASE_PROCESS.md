# Release Process

Clack publishes preliminary macOS builds through GitHub Releases. Early artifacts are useful for testing, but they should stay marked as prereleases until signing and notarization are in place.

## Versioning

Use semantic versioning once releases begin:

- `MAJOR` for incompatible changes.
- `MINOR` for new user-facing features.
- `PATCH` for fixes and small maintenance releases.

Early releases may use `0.x.y` while the product is still changing quickly. Alpha builds should use prerelease tags such as `v0.1.0-alpha.1`.

## Release Checklist

1. Confirm all CI checks pass on `main`.
2. Update `CHANGELOG.md`.
3. Remove local build artifacts that should never enter source archives, especially `.build`, `DerivedData`, `.vercel`, `site/dist`, `node_modules`, `.DS_Store`, and `__MACOSX`.
4. Run the release gates:

```sh
./scripts/check_repo_hygiene.sh --working-tree
./scripts/check_secrets.sh
./scripts/check_file_sizes.sh
./scripts/test_release_hygiene.sh
swift run ClackCoreChecks
swift build --configuration release
BUILD_UNIVERSAL=0 ./scripts/build_app.sh
```

5. Package the DMG with `./scripts/package_dmg.sh` when testing release assets locally.
6. Confirm the app artifact is Universal 2 when supported.
7. Remove local build output again before source export because the build commands recreate `.build`:

```sh
rm -rf .build DerivedData
./scripts/check_repo_hygiene.sh --working-tree
```

8. For clean source sharing, use the audited source exporter instead of zipping the working directory:

```sh
./scripts/export_source.sh /tmp/clack-source-clean.zip
./scripts/audit_archive.sh /tmp/clack-source-clean.zip
```

The default export requires a clean git worktree and uses `git archive HEAD`. Commit intended source changes before exporting so the archive cannot omit untracked V1 work.

9. Confirm source archives do not contain generated, local, secret, distribution, or build artifacts.
10. Confirm privacy docs still match storage behavior, especially redacted-only persistence and image/OCR limitations.
11. Tag the release with `vX.Y.Z` or `vX.Y.Z-alpha.N`.
12. The release workflow publishes a dated GitHub prerelease with dated DMG, zip, and checksum assets.
13. Sign and notarize the app when credentials are available.
14. Replace unsigned artifacts before promoting a release out of prerelease.
15. Update the website download link.
16. Update the Homebrew cask in the project tap.

## Distribution

GitHub Releases should be the source of truth for downloadable artifacts. The website can link to the latest release, but it should not hide the GitHub release history.

Preliminary builds use the release date in both the title and artifact names, for example `Clack-0.1.0-alpha.1-2026-05-19.dmg`.

The project-owned Homebrew tap lives at [In-sp3ctr3/homebrew-tap](https://github.com/In-sp3ctr3/homebrew-tap). After publishing a new release, update `Casks/clack.rb` with the new version, release date, and DMG SHA-256, then confirm:

```sh
brew install --cask In-sp3ctr3/tap/clack
```

The cask can move to Homebrew's official cask repository after stable signed and notarized releases are available and the project meets Homebrew's acceptance expectations.

## Signing and Notarization

Unsigned alpha builds are acceptable for early testers, but stable releases should be signed and notarized.

Signing and notarization require:

- An Apple Developer Program account.
- A Developer ID Application certificate.
- A hardened runtime signing configuration.
- Notarization credentials stored as GitHub Actions secrets.
- A local verification pass using `spctl` and `codesign`.

Until those credentials exist, release notes and install docs must clearly state that alpha builds are unsigned and not notarized.

## Packages

Clack is a desktop app, so GitHub Packages is not expected to be part of the first release. If the project later publishes reusable libraries or package-manager artifacts, that decision should be documented here.

## Source Archive Safety

Do not manually archive the repository from Finder. macOS zip workflows can include `.DS_Store`, `__MACOSX`, build output, local Vercel state, and untracked files that were never meant to ship.

Use `./scripts/export_source.sh` for source handoffs. Use `./scripts/audit_archive.sh <zip>` for any archive received from another process before sharing it publicly.
