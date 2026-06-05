# Privacy Model

Clack's core job is to remember clipboard contents. That makes privacy part of the product, not an afterthought.

## Default Position

- Clipboard history is local-first.
- Clipboard contents should not be transmitted to a server by default.
- Logs should not contain clipboard contents.
- Tests and fixtures should not contain real user clipboard data.
- Users should be able to clear history.
- Clack scans text locally before storing it when auto-redaction is enabled.
- Detected sensitive text should be replaced with redaction markers before it is written to history when redacted-only storage is enabled.
- Images and screenshots are not OCR-redacted in V1.

## Current Storage

Clack stores clipboard history in the user's Application Support directory:

```text
~/Library/Application Support/Clack/history.json
```

The file is local JSON so the early app is easy to inspect and debug. It can include copied text, copied file paths, image data, pasteboard type names, and source metadata when those items are captured. Image history is off by default because screenshots and images are not OCR-redacted in V1. When auto-redaction is enabled with redacted-only storage, likely sensitive text is sanitized before it is written.

Sensitive rich text is downgraded to sanitized plain text for v1 redaction. Original RTF/HTML representations are cleared because they can preserve the original secret even when visible plain text is redacted.

Sensitive file paths are skipped under safe storage policies rather than storing redacted display text with original paths still attached. File URL clips store references to paths only; Clack does not read or store file contents by default. Images are not OCR-scanned in V1, so Clack does not claim screenshots are redacted.

Preferences can reduce what Clack stores. Users can disable text, files, or images; set a history limit; clear unpinned history; clear history on quit; and temporarily ignore new copies.

## Sensitive Data

Users often copy passwords, tokens, private messages, addresses, financial data, and work material. Clack should assume clipboard data may be sensitive even when it looks ordinary.

Auto-redaction detects likely API keys, bearer tokens, JWTs, password assignments, private key blocks, credit card numbers that pass Luhn validation, email addresses, phone numbers, IP addresses, MAC addresses, URLs with credentials, environment secrets, and database URLs. Users can disable categories such as IP addresses in Privacy preferences.

The default storage policy is redacted-only for sensitive text. Users may choose to keep originals or skip sensitive clips, but keeping originals is not recommended because local history may contain secrets. Known sensitive originals are hidden in history previews and are not restored by default in V1.

Copy Redacted and Paste Redacted are available for text and rich text clips. Redacted restore is not available for images or file clips in V1 because Clack does not OCR images and does not rewrite referenced files.

## Metadata

Clack may store metadata such as first copied time, last copied time, copy count, pinned state, pasteboard types, source app, bundle identifier, process identifier, source confidence, and source observation time.

Source confidence is explicit because macOS does not expose guaranteed origin metadata for every pasteboard change. Clack records whether the label came from the frontmost application at the time of the pasteboard change, a recently active app fallback, or an unknown source. Universal Clipboard participates through the general pasteboard, but Apple does not provide a public macOS API for its remote-device origin.

## Network Behavior

Clack's clipboard history features are local. The app does not need a server to store or restore clipboard items.

Auto-redaction is deterministic and local. It does not call OpenAI, Anthropic, Google, Vercel, hosted embeddings, telemetry endpoints, or any other network service for v1 redaction.

Opening release pages, website links, or system settings may leave the app through macOS or the user's browser. Future diagnostics, update checks, or sync features should be opt-in or clearly documented before release.

## Future Review Areas

- Storage encryption.
- Ignored apps, pasteboard types, and regular expression rules.
- More sensitive-history dashboard actions and expiration controls.
- Protected originals encrypted with local authentication.
- Configurable retention limits.
- Crash reporting policy.
- Optional diagnostics with explicit consent.
