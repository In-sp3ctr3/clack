# Changelog

All notable changes to Clack will be documented in this file.

This project follows a simple versioned changelog format inspired by Keep a Changelog.

## 1.0.0 - 2026-06-05

### Added

- Added the initial open-source repository foundation.
- Added the first native macOS menu bar app scaffold.
- Added local clipboard history storage, search, pinning, deletion, clearing, and preferences.
- Added Swift checks for clipboard history behavior.
- Added multi-pane preferences for general, storage, appearance, pins, ignore, and advanced settings.
- Added preliminary release packaging for version tags.
- Added dated GitHub prereleases for preliminary builds.
- Added DMG packaging for local builds and GitHub prereleases.
- Added a custom macOS app icon.
- Added a Vercel-ready download page scaffold.
- Added formatted text, file, and image clipboard storage.
- Added image thumbnails in the menu and image previews in the hover detail card.
- Added confidence-based source app metadata.
- Added configurable shortcuts for opening Clack, pinning items, and deleting items.
- Added a compact row-anchored hover preview for clipboard content and metadata.
- Added local auto-redaction for likely secrets before clipboard content is persisted.
- Added redaction categories, redacted-only storage policy, redaction badges, and stored-history scanning.
- Added repository hygiene, clean source export, and high-confidence secret scan scripts.
- Added safe previews for sensitive originals and Copy Redacted/Paste Redacted actions for text clips.
- Added audited source archive checks and Swift source-size enforcement.

### Changed

- Aligned download copy and preferences with the current alpha behavior.
- Added selected-row keyboard navigation in the clipboard popover.
- Improved accessibility labels and hints across the menu bar, popover, and preferences.
- Refined the clipboard menu header, footer, image rows, and keyboard shortcuts.
- Refined preferences layout, tab switching, hit targets, pins table, and ignore list panels.
- Sensitive rich text is stored as sanitized plain text when redaction is applied.
- Image history is off by default because images and screenshots are not OCR-redacted in V1.
- File URL clips no longer keep Finder image preview data.

### Fixed

- Fixed stale hover preview popovers remaining visible after pointer movement.
- Fixed preference panes clipping their toolbar or bottom content at the default window size.
- Fixed preview delay and image height preference clamp mismatches.
- Fixed silent automatic paste permission failures by surfacing Accessibility permission guidance.
- Fixed silent global hotkey registration failures by surfacing shortcut registration warnings.
