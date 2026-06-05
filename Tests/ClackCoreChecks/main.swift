import ClackCore
import Darwin
import Foundation

private struct CheckFailure: Error, CustomStringConvertible {
  let description: String
}

private struct Check {
  let name: String
  let run: @MainActor () throws -> Void
}

@main
struct ClackCoreChecks {
  @MainActor
  static func main() {
    let checks: [Check] = [
      Check(name: "recording a copy adds a new item", run: testRecordCopyAddsNewItem),
      Check(name: "duplicate copies update the existing item", run: testDuplicateCopyUpdatesExistingItem),
      Check(name: "restored items move to newest position", run: testRestoredItemsMoveToNewestPosition),
      Check(name: "history limit prunes old unpinned items", run: testHistoryLimitPrunesOldUnpinnedItems),
      Check(name: "pinned items survive limit and clear", run: testPinnedItemsSurviveLimitAndClear),
      Check(name: "search matches content and source app", run: testSearchMatchesContentAndSourceApp),
      Check(name: "search supports exact and regex modes", run: testSearchSupportsExactAndRegexModes),
      Check(name: "formatted text stores rich representations", run: testFormattedTextStoresRichRepresentations),
      Check(name: "source confidence persists and updates", run: testSourceConfidencePersistsAndUpdates),
      Check(name: "file copies store URLs and deduplicate", run: testFileCopiesStoreURLsAndDeduplicate),
      Check(name: "file copies clear stale preview image data", run: testFileCopiesClearStalePreviewImageData),
      Check(name: "loaded file history clears stale preview image data", run: testLoadedFileHistoryClearsStalePreviewImageData),
      Check(name: "image copies store data and metadata", run: testImageCopiesStoreDataAndMetadata),
      Check(name: "persistence loads and saves items", run: testPersistenceLoadsAndSavesItems),
      Check(name: "legacy text history decodes with defaults", run: testLegacyTextHistoryDecodesWithDefaults),
      Check(name: "whitespace-only content is ignored", run: testWhitespaceOnlyClipboardContentIsIgnored),
      Check(name: "preferences persist values and ignore lists", run: testPreferencesPersistValuesAndIgnoreLists),
      Check(name: "redaction detects required categories", run: testRedactionDetectsRequiredCategories),
      Check(name: "redaction avoids required false positives", run: testRedactionAvoidsRequiredFalsePositives),
      Check(name: "redaction category toggles are honored", run: testRedactionCategoryTogglesAreHonored),
      Check(name: "redaction overlap handling preserves readable context", run: testRedactionOverlapHandlingPreservesReadableContext),
      Check(name: "redaction handles unicode ranges", run: testRedactionHandlesUnicodeRanges),
      Check(name: "sensitive content policy decisions are safe", run: testSensitiveContentPolicyDecisionsAreSafe),
      Check(name: "redacted item JSON excludes original secrets", run: testRedactedItemJSONExcludesOriginalSecrets),
      Check(name: "rich text redaction clears original representations", run: testRichTextRedactionClearsOriginalRepresentations),
      Check(name: "sensitive file paths are skipped", run: testSensitiveFilePathsAreSkipped),
      Check(name: "history migration redacts stored items", run: testHistoryMigrationRedactsStoredItems),
      Check(name: "history migration creates backup before mutation", run: testHistoryMigrationCreatesBackupBeforeMutation),
      Check(name: "store original marks sensitivity", run: testStoreOriginalMarksSensitivity),
      Check(name: "sensitive original display is safe", run: testSensitiveOriginalDisplayIsSafe),
      Check(name: "restore resolver honors redaction modes", run: testRestoreResolverHonorsRedactionModes),
      Check(name: "restore resolver fails closed for sensitive metadata", run: testRestoreResolverFailsClosedForSensitiveMetadata),
      Check(name: "standalone provider tokens redact", run: testStandaloneProviderTokensRedact)
    ]

    do {
      for check in checks {
        try check.run()
        print("ok - \(check.name)")
      }

      print("\nAll ClackCore checks passed.")
    } catch {
      fputs("Check failed: \(error)\n", stderr)
      exit(1)
    }
  }

  @MainActor
  private static func testRecordCopyAddsNewItem() throws {
    let store = ClipboardHistoryStore(maxStoredItems: 10, loadSavedItems: false)
    let copiedAt = Date(timeIntervalSince1970: 100)

    let item = store.recordCopy(
      "hello world",
      sourceApp: "Safari",
      sourceBundleIdentifier: "com.apple.Safari",
      sourceProcessIdentifier: 42,
      sourceConfidence: .frontmostApplication,
      sourceCapturedAt: copiedAt,
      pasteboardTypes: ["public.utf8-plain-text"],
      at: copiedAt
    )

    try expect(item?.content == "hello world", "expected copied content to be stored")
    try expect(store.items.count == 1, "expected one stored item")
    try expect(store.items.first?.kind == .text, "expected text kind to be stored")
    try expect(store.items.first?.sourceApp == "Safari", "expected source app to be stored")
    try expect(store.items.first?.sourceBundleIdentifier == "com.apple.Safari", "expected source bundle id")
    try expect(store.items.first?.sourceProcessIdentifier == 42, "expected source pid")
    try expect(store.items.first?.sourceConfidence == .frontmostApplication, "expected source confidence")
    try expect(store.items.first?.sourceCapturedAt == copiedAt, "expected source capture date")
    try expect(store.items.first?.pasteboardTypes == ["public.utf8-plain-text"], "expected pasteboard types")
    try expect(store.items.first?.firstCopiedAt == copiedAt, "expected first copy date to match")
    try expect(store.items.first?.lastCopiedAt == copiedAt, "expected last copy date to match")
    try expect(store.items.first?.copyCount == 1, "expected first copy count to be one")
  }

  @MainActor
  private static func testFormattedTextStoresRichRepresentations() throws {
    let store = ClipboardHistoryStore(maxStoredItems: 10, loadSavedItems: false)
    let rtf = ClipboardDataRepresentation(type: "public.rtf", data: Data("{\\rtf1 bold}".utf8))
    let html = ClipboardDataRepresentation(type: "public.html", data: Data("<b>bold</b>".utf8))

    store.recordItem(
      kind: .richText,
      content: "bold",
      sourceApp: "Pages",
      pasteboardTypes: ["public.rtf", "public.html", "public.utf8-plain-text"],
      richTextRepresentations: [rtf, html],
      at: Date(timeIntervalSince1970: 100)
    )
    store.recordItem(
      kind: .richText,
      content: "bold",
      sourceApp: "Pages",
      pasteboardTypes: ["public.rtf", "public.html", "public.utf8-plain-text"],
      richTextRepresentations: [rtf, html],
      at: Date(timeIntervalSince1970: 200)
    )

    let item = try require(store.items.first, "expected formatted text item")
    try expect(store.items.count == 1, "expected duplicate rich text to reuse the stored item")
    try expect(item.kind == .richText, "expected formatted text kind")
    try expect(item.richTextRepresentations == [rtf, html], "expected rich text representations")
    try expect(item.copyCount == 2, "expected rich text copy count to increment")
    try expect(item.byteCount >= rtf.data.count + html.data.count, "expected rich text byte count")
    try expect(item.richTextTypeDescription == "public.rtf, public.html", "expected rich text type summary")

    store.searchText = "formatted"
    try expect(store.filteredItems.count == 1, "expected kind search match")
  }

  @MainActor
  private static func testSourceConfidencePersistsAndUpdates() throws {
    let store = ClipboardHistoryStore(maxStoredItems: 10, loadSavedItems: false)
    let firstDate = Date(timeIntervalSince1970: 100)
    let secondDate = Date(timeIntervalSince1970: 200)

    store.recordCopy(
      "source test",
      sourceApp: "Notes",
      sourceConfidence: .recentApplication,
      sourceCapturedAt: firstDate,
      at: firstDate
    )
    store.recordCopy(
      "source test",
      sourceApp: "Mail",
      sourceConfidence: .frontmostApplication,
      sourceCapturedAt: secondDate,
      at: secondDate
    )

    let item = try require(store.items.first, "expected source item")
    try expect(item.sourceApp == "Mail", "expected source app to update")
    try expect(item.sourceConfidence == .frontmostApplication, "expected source confidence to update")
    try expect(item.sourceCapturedAt == secondDate, "expected source capture date to update")
    try expect(item.copyCount == 2, "expected duplicate count to update")
  }

  @MainActor
  private static func testSearchSupportsExactAndRegexModes() throws {
    let item = ClipboardItem(
      content: "invoice 1042",
      sourceApp: "Preview",
      firstCopiedAt: Date(timeIntervalSince1970: 100),
      lastCopiedAt: Date(timeIntervalSince1970: 100)
    )

    try expect(item.matches("invoice", mode: .contains), "expected contains search to match substring")
    try expect(!item.matches("invoice", mode: .exact), "expected exact search to reject substring")
    try expect(item.matches("invoice 1042", mode: .exact), "expected exact search to match full value")
    try expect(item.matches("invoice \\d+", mode: .regularExpression), "expected regex search to match")
    try expect(!item.matches("[", mode: .regularExpression), "expected invalid regex to fail closed")
  }

  @MainActor
  private static func testDuplicateCopyUpdatesExistingItem() throws {
    let store = ClipboardHistoryStore(maxStoredItems: 10, loadSavedItems: false)
    let firstDate = Date(timeIntervalSince1970: 100)
    let secondDate = Date(timeIntervalSince1970: 200)

    store.recordCopy("repeat me", sourceApp: "Notes", at: firstDate)
    store.recordCopy("repeat me", sourceApp: "Mail", at: secondDate)

    try expect(store.items.count == 1, "expected duplicate content to reuse the stored item")
    try expect(store.items.first?.copyCount == 2, "expected duplicate copy count to increment")
    try expect(store.items.first?.firstCopiedAt == firstDate, "expected first copy date to remain stable")
    try expect(store.items.first?.lastCopiedAt == secondDate, "expected last copy date to update")
    try expect(store.items.first?.sourceApp == "Mail", "expected latest source app to update")
  }

  @MainActor
  private static func testRestoredItemsMoveToNewestPosition() throws {
    let store = ClipboardHistoryStore(maxStoredItems: 10, loadSavedItems: false)

    guard let first = store.recordCopy("first", at: Date(timeIntervalSince1970: 100)) else {
      throw CheckFailure(description: "expected first item")
    }

    store.recordCopy("second", at: Date(timeIntervalSince1970: 200))
    store.markRestored(first.id, at: Date(timeIntervalSince1970: 300))

    try expect(store.items.map(\.content) == ["first", "second"], "expected restored item to move to top")
    try expect(store.items.first?.copyCount == 2, "expected restore to increment copy count")
    try expect(store.items.first?.firstCopiedAt == Date(timeIntervalSince1970: 100), "expected first copy date to remain")
    try expect(store.items.first?.lastCopiedAt == Date(timeIntervalSince1970: 300), "expected restored date to be latest")
  }

  @MainActor
  private static func testHistoryLimitPrunesOldUnpinnedItems() throws {
    let store = ClipboardHistoryStore(maxStoredItems: 3, loadSavedItems: false)

    store.recordCopy("one", at: Date(timeIntervalSince1970: 1))
    store.recordCopy("two", at: Date(timeIntervalSince1970: 2))
    store.recordCopy("three", at: Date(timeIntervalSince1970: 3))
    store.recordCopy("four", at: Date(timeIntervalSince1970: 4))

    try expect(store.items.map(\.content) == ["four", "three", "two"], "expected newest three items")
  }

  @MainActor
  private static func testPinnedItemsSurviveLimitAndClear() throws {
    let store = ClipboardHistoryStore(maxStoredItems: 2, loadSavedItems: false)

    guard let pinned = store.recordCopy("pinned", at: Date(timeIntervalSince1970: 1)) else {
      throw CheckFailure(description: "expected pinned item to be created")
    }

    store.togglePin(pinned.id)
    store.recordCopy("two", at: Date(timeIntervalSince1970: 2))
    store.recordCopy("three", at: Date(timeIntervalSince1970: 3))
    store.recordCopy("four", at: Date(timeIntervalSince1970: 4))
    store.clearUnpinned()

    try expect(store.items.map(\.content) == ["pinned"], "expected pinned item to survive clear")
    try expect(store.items.first?.isPinned == true, "expected remaining item to be pinned")
  }

  @MainActor
  private static func testSearchMatchesContentAndSourceApp() throws {
    let store = ClipboardHistoryStore(maxStoredItems: 10, loadSavedItems: false)

    store.recordCopy("invoice 1042", sourceApp: "Preview")
    store.recordCopy("meeting notes", sourceApp: "Notes")

    store.searchText = "preview"
    try expect(store.filteredItems.map(\.content) == ["invoice 1042"], "expected source-app search match")

    store.searchText = "meeting"
    try expect(store.filteredItems.map(\.content) == ["meeting notes"], "expected content search match")
  }

  @MainActor
  private static func testFileCopiesStoreURLsAndDeduplicate() throws {
    let store = ClipboardHistoryStore(maxStoredItems: 10, loadSavedItems: false)
    let fileURLs = [
      "/Users/example/Desktop/Invoice.pdf",
      "/Users/example/Desktop/Notes.txt"
    ]

    store.recordItem(
      kind: .file,
      content: "Invoice.pdf\nNotes.txt",
      sourceApp: "Finder",
      pasteboardTypes: ["public.file-url"],
      fileURLs: fileURLs,
      at: Date(timeIntervalSince1970: 100)
    )
    store.recordItem(
      kind: .file,
      content: "Invoice.pdf\nNotes.txt",
      sourceApp: "Finder",
      pasteboardTypes: ["public.file-url"],
      fileURLs: fileURLs,
      at: Date(timeIntervalSince1970: 200)
    )

    try expect(store.items.count == 1, "expected duplicate file URLs to reuse the stored item")
    try expect(store.items.first?.kind == .file, "expected file kind")
    try expect(store.items.first?.fileURLs == fileURLs, "expected file URLs to be stored")
    try expect(store.items.first?.copyCount == 2, "expected file copy count to increment")
    try expect(store.items.first?.preview.contains("2 files") == true, "expected multi-file preview")

    store.searchText = "Invoice.pdf"
    try expect(store.filteredItems.count == 1, "expected file name search match")
  }

  @MainActor
  private static func testFileCopiesClearStalePreviewImageData() throws {
    let store = ClipboardHistoryStore(maxStoredItems: 10, loadSavedItems: false)
    let firstImageData = Data([0x89, 0x50, 0x4E, 0x47])
    let fileURL = "/Users/example/Desktop/Screenshot.png"

    store.recordItem(
      kind: .file,
      content: "Screenshot.png",
      sourceApp: "Finder",
      pasteboardTypes: ["public.file-url"],
      fileURLs: [fileURL],
      imageData: firstImageData,
      imageContentType: "public.png",
      imagePixelWidth: 1440,
      imagePixelHeight: 900,
      at: Date(timeIntervalSince1970: 100)
    )
    store.recordItem(
      kind: .file,
      content: "Screenshot.png",
      sourceApp: "Finder",
      pasteboardTypes: ["public.file-url"],
      fileURLs: [fileURL],
      at: Date(timeIntervalSince1970: 200)
    )

    let item = try require(store.items.first, "expected image file item")
    try expect(item.kind == .file, "expected Finder image copy to keep file semantics")
    try expect(item.fileURLs == [fileURL], "expected file URL to remain available")
    try expect(item.imageData == nil, "expected file duplicate to clear stale preview image data")
    try expect(item.imageContentType == nil, "expected file duplicate to clear stale preview content type")
    try expect(item.imageSizeDescription == nil, "expected file duplicate to clear stale preview dimensions")
    try expect(item.copyCount == 2, "expected duplicate image file copy count")
  }

  @MainActor
  private static func testLoadedFileHistoryClearsStalePreviewImageData() throws {
    let staleItem = ClipboardItem(
      kind: .file,
      content: "Screenshot.png",
      firstCopiedAt: Date(timeIntervalSince1970: 100),
      lastCopiedAt: Date(timeIntervalSince1970: 100),
      fileURLs: ["/Users/example/Desktop/Screenshot.png"],
      imageData: Data([1, 2, 3]),
      imageContentType: "public.png",
      imagePixelWidth: 20,
      imagePixelHeight: 20
    )
    let persistence = InMemoryHistoryPersistence(items: [staleItem])
    let store = ClipboardHistoryStore(maxStoredItems: 10, persistence: persistence)
    let item = try require(store.items.first, "expected loaded file item")

    try expect(item.kind == .file, "expected loaded item to remain file kind")
    try expect(item.fileURLs == ["/Users/example/Desktop/Screenshot.png"], "expected file path to remain")
    try expect(item.imageData == nil, "expected loaded file item to clear stale image data")
    try expect(item.imageContentType == nil, "expected loaded file item to clear stale image content type")
    try expect(item.imageSizeDescription == nil, "expected loaded file item to clear stale image dimensions")
    try expect(persistence.savedItems.first?.imageData == nil, "expected normalized load to persist cleared file image data")
  }

  @MainActor
  private static func testImageCopiesStoreDataAndMetadata() throws {
    let store = ClipboardHistoryStore(maxStoredItems: 10, loadSavedItems: false)
    let imageData = Data([0x89, 0x50, 0x4E, 0x47])

    let item = store.recordItem(
      kind: .image,
      content: "Image",
      sourceApp: "Preview",
      sourceBundleIdentifier: "com.apple.Preview",
      pasteboardTypes: ["public.png", "public.tiff"],
      imageData: imageData,
      imageContentType: "public.png",
      imagePixelWidth: 12,
      imagePixelHeight: 10,
      at: Date(timeIntervalSince1970: 100)
    )

    try expect(item?.kind == .image, "expected image kind")
    try expect(item?.imageData == imageData, "expected image data")
    try expect(item?.byteCount == imageData.count, "expected image byte count")
    try expect(item?.preview == "Image (12x10)", "expected image dimensions in preview")
    try expect(item?.sourceBundleIdentifier == "com.apple.Preview", "expected source bundle id")

    store.searchText = "public.png"
    try expect(store.filteredItems.count == 1, "expected pasteboard type search match")
  }

  @MainActor
  private static func testPersistenceLoadsAndSavesItems() throws {
    let savedItem = ClipboardItem(
      content: "saved",
      firstCopiedAt: Date(timeIntervalSince1970: 1),
      lastCopiedAt: Date(timeIntervalSince1970: 1)
    )
    let persistence = InMemoryHistoryPersistence(items: [savedItem])
    let store = ClipboardHistoryStore(maxStoredItems: 10, persistence: persistence)

    try expect(store.items.map(\.content) == ["saved"], "expected saved item to load")

    store.recordCopy("new", at: Date(timeIntervalSince1970: 2))

    try expect(persistence.savedItems.map(\.content) == ["new", "saved"], "expected new item to persist")
  }

  private static func testLegacyTextHistoryDecodesWithDefaults() throws {
    let json = """
    [{
      "id": "00000000-0000-0000-0000-000000000001",
      "content": "old text item",
      "sourceApp": "Notes",
      "firstCopiedAt": "2026-05-19T12:00:00Z",
      "lastCopiedAt": "2026-05-19T12:05:00Z",
      "copyCount": 3,
      "isPinned": true
    }]
    """

    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    let items = try decoder.decode([ClipboardItem].self, from: Data(json.utf8))

    try expect(items.first?.kind == .text, "expected missing kind to default to text")
    try expect(items.first?.pasteboardTypes == [], "expected missing pasteboard types to default empty")
    try expect(items.first?.fileURLs == [], "expected missing file URLs to default empty")
    try expect(items.first?.imageData == nil, "expected missing image data to default nil")
    try expect(items.first?.redactedContent == nil, "expected missing redacted content to default nil")
    try expect(items.first?.richTextRepresentations == [], "expected missing rich text data to default empty")
    try expect(items.first?.sourceConfidence == .frontmostApplication, "expected legacy source confidence")
  }

  @MainActor
  private static func testWhitespaceOnlyClipboardContentIsIgnored() throws {
    let store = ClipboardHistoryStore(maxStoredItems: 10, loadSavedItems: false)

    let item = store.recordCopy("   \n\t   ")
    let emptyRichTextItem = store.recordItem(kind: .richText, content: "formatted", richTextRepresentations: [])
    let emptyFileItem = store.recordItem(kind: .file, content: "", fileURLs: [])
    let emptyImageItem = store.recordItem(kind: .image, content: "Image", imageData: Data())

    try expect(item == nil, "expected whitespace-only copy to be ignored")
    try expect(emptyRichTextItem == nil, "expected empty rich text copy to be ignored")
    try expect(emptyFileItem == nil, "expected empty file copy to be ignored")
    try expect(emptyImageItem == nil, "expected empty image copy to be ignored")
    try expect(store.items.isEmpty, "expected no stored items")
  }

  @MainActor
  private static func testPreferencesPersistValuesAndIgnoreLists() throws {
    let suiteName = "ClackCoreChecks-\(UUID().uuidString)"
    guard let defaults = UserDefaults(suiteName: suiteName) else {
      throw CheckFailure(description: "expected test defaults suite")
    }
    defer {
      defaults.removePersistentDomain(forName: suiteName)
    }

    let preferences = ClackPreferences(defaults: defaults)
    preferences.setHistoryLimit(75)
    preferences.saveText = false
    preferences.saveFiles = true
    try expect(!preferences.saveImages, "expected image history to default off for privacy-first V1")
    preferences.saveImages = true
    preferences.pasteAutomatically = true
    preferences.pasteWithoutFormatting = true
    preferences.sortMode = .content
    preferences.searchMode = .exact
    preferences.openShortcut = ClackKeyboardShortcut(keyCode: 9, character: "V", modifiers: ClackKeyboardShortcut.command)
    preferences.showFooter = false
    preferences.addIgnoredApplication("Safari")
    preferences.addIgnoredApplication("Safari")
    preferences.addIgnoredPasteboardType("public.png")
    preferences.resetIgnoredPasteboardTypes()
    preferences.addIgnoredRegularExpression("token_[a-z]+")
    preferences.temporarilyIgnoreNewCopies = true

    let reloadedPreferences = ClackPreferences(defaults: defaults)

    try expect(reloadedPreferences.historyLimit == 75, "expected history limit to persist")
    try expect(reloadedPreferences.saveText == false, "expected save text setting to persist")
    try expect(reloadedPreferences.saveFiles, "expected save files setting to persist")
    try expect(reloadedPreferences.saveImages, "expected save images setting to persist")
    try expect(reloadedPreferences.pasteAutomatically, "expected paste automatically setting to persist")
    try expect(reloadedPreferences.pasteWithoutFormatting, "expected paste formatting setting to persist")
    try expect(reloadedPreferences.sortMode == .content, "expected sort mode to persist")
    try expect(reloadedPreferences.searchMode == .exact, "expected search mode to persist")
    try expect(reloadedPreferences.openShortcut.display == "⌘V", "expected open shortcut to persist")
    try expect(reloadedPreferences.showFooter == false, "expected footer setting to persist")
    try expect(reloadedPreferences.ignoredApplications == ["Safari"], "expected ignored app list to stay unique")
    try expect(
      reloadedPreferences.ignoredPasteboardTypes == ClackPreferences.defaultIgnoredPasteboardTypes,
      "expected ignored pasteboard types to reset to defaults"
    )
    try expect(reloadedPreferences.ignoredRegularExpressions == ["token_[a-z]+"], "expected ignored regex to persist")
    try expect(reloadedPreferences.temporarilyIgnoreNewCopies, "expected ignore toggle to persist")
    try expect(reloadedPreferences.autoRedactionEnabled, "expected auto-redaction to default on")
    try expect(reloadedPreferences.redactionStoragePolicy == .storeRedacted, "expected redacted-only storage by default")
    try expect(reloadedPreferences.enabledRedactionCategories.contains(.ipAddress), "expected IP redaction to default on")
    try expect(reloadedPreferences.enabledRedactionCategories.contains(.sensitiveFilePath), "expected sensitive file path redaction to default on")

    reloadedPreferences.disableRedactionCategory(.ipAddress)
    reloadedPreferences.redactionStoragePolicy = .skipSensitive
    reloadedPreferences.showRedactionBadges = false
    reloadedPreferences.maxRedactionScanBytes = 500_000

    let redactionReload = ClackPreferences(defaults: defaults)
    try expect(!redactionReload.enabledRedactionCategories.contains(.ipAddress), "expected category toggle to persist")
    try expect(redactionReload.redactionStoragePolicy == .skipSensitive, "expected storage policy to persist")
    try expect(!redactionReload.showRedactionBadges, "expected badge preference to persist")
    try expect(redactionReload.maxRedactionScanBytes == 500_000, "expected scan byte limit to persist")
  }

  private static func testRedactionDetectsRequiredCategories() throws {
    let cases: [(String, RedactionCategory, String)] = [
      (
        "OPENAI_API_KEY=sk-test-abcdefghijklmnopqrstuvwxyz123456",
        .apiKey,
        "OPENAI_API_KEY=[REDACTED:API_KEY]"
      ),
      (
        "Authorization: Bearer fake_bearer_token_1234567890",
        .bearerToken,
        "Authorization: Bearer [REDACTED:BEARER_TOKEN]"
      ),
      (
        "DATABASE_URL=postgres://admin:hunter2@10.0.0.4:5432/prod",
        .databaseURL,
        "DATABASE_URL=[REDACTED:DATABASE_URL]"
      ),
      (
        "-----BEGIN PRIVATE KEY-----\nabc123\n-----END PRIVATE KEY-----",
        .privateKey,
        "[REDACTED:PRIVATE_KEY]"
      ),
      (
        "-----BEGIN OPENSSH PRIVATE KEY-----\nabc123\n-----END OPENSSH PRIVATE KEY-----",
        .sshPrivateKey,
        "[REDACTED:SSH_PRIVATE_KEY]"
      ),
      (
        "card 4111 1111 1111 1111",
        .creditCard,
        "card [REDACTED:CREDIT_CARD]"
      ),
      (
        "email person@example.test",
        .email,
        "email [REDACTED:EMAIL]"
      ),
      (
        "phone +1 (555) 123-4567",
        .phoneNumber,
        "phone [REDACTED:PHONE]"
      ),
      (
        "ip 192.168.1.25",
        .ipAddress,
        "ip [REDACTED:IP_ADDRESS]"
      ),
      (
        "mac 00:1A:2B:3C:4D:5E",
        .macAddress,
        "mac [REDACTED:MAC_ADDRESS]"
      ),
      (
        "url https://user:pass@example.test/path",
        .urlWithCredentials,
        "url [REDACTED:URL_CREDENTIALS]"
      ),
      (
        "SERVICE_SECRET=fake_secret_value_123",
        .environmentSecret,
        "SERVICE_SECRET=[REDACTED:ENV_SECRET]"
      ),
      (
        "path /Users/example/project/.env.production",
        .sensitiveFilePath,
        "path [REDACTED:SENSITIVE_FILE_PATH]"
      ),
      (
        "ssh /Users/example/.ssh/config",
        .sensitiveFilePath,
        "ssh [REDACTED:SENSITIVE_FILE_PATH]"
      ),
      (
        "key ./certs/client.p12",
        .sensitiveFilePath,
        "key [REDACTED:SENSITIVE_FILE_PATH]"
      )
    ]

    for (input, category, expectedOutput) in cases {
      let result = RedactionEngine().redact(
        input,
        enabledCategories: RedactionCategory.defaultEnabledRedactionCategories
      )
      try expect(result.categories.contains(category), "expected \(category.rawValue) to be detected")
      try expect(result.redacted == expectedOutput, "expected redacted output for \(category.rawValue)")
    }

    let jwt = "token eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.signatureABC123"
    let jwtResult = RedactionEngine().redact(
      jwt,
      enabledCategories: RedactionCategory.defaultEnabledRedactionCategories
    )
    try expect(jwtResult.categories.contains(.jwt), "expected JWT to be detected")
    try expect(jwtResult.redacted == "token [REDACTED:JWT]", "expected JWT token to redact")
  }

  private static func testRedactionAvoidsRequiredFalsePositives() throws {
    let input = """
    Version 1.2.3 should stay.
    Card 1234 5678 9012 3456 should stay.
    UUID 550e8400-e29b-41d4-a716-446655440000 should stay.
    SHA 9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08 should stay.
    ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABAQCfakepublickey should stay.
    The word password without an assignment should stay.
    /Users/example/Documents/notes.txt should stay.
    config.json should stay.
    """

    let result = RedactionEngine().redact(
      input,
      enabledCategories: RedactionCategory.defaultEnabledRedactionCategories
    )

    try expect(!result.containsSensitiveData, "expected false-positive sample to remain untouched")
    try expect(result.redacted == input, "expected false-positive sample to remain identical")
  }

  private static func testRedactionCategoryTogglesAreHonored() throws {
    let engine = RedactionEngine()
    let ipText = "connect to 10.0.0.4"
    let emailText = "send to person@example.test"

    try expect(
      engine.redact(ipText, enabledCategories: [.ipAddress]).redacted == "connect to [REDACTED:IP_ADDRESS]",
      "expected IP address to redact when enabled"
    )
    try expect(
      engine.redact(ipText, enabledCategories: []).redacted == ipText,
      "expected IP address to remain when disabled"
    )
    try expect(
      engine.redact(emailText, enabledCategories: [.email]).redacted == "send to [REDACTED:EMAIL]",
      "expected email to redact when enabled"
    )
    try expect(
      engine.redact(emailText, enabledCategories: [.ipAddress]).redacted == emailText,
      "expected email to remain when disabled"
    )
    let sensitivePathText = "open /Users/example/project/.env"
    try expect(
      engine.redact(sensitivePathText, enabledCategories: [.sensitiveFilePath]).redacted == "open [REDACTED:SENSITIVE_FILE_PATH]",
      "expected sensitive file path to redact when enabled"
    )
    try expect(
      engine.redact(sensitivePathText, enabledCategories: [.apiKey]).redacted == sensitivePathText,
      "expected sensitive file path to remain when category disabled"
    )
  }

  private static func testRedactionOverlapHandlingPreservesReadableContext() throws {
    let engine = RedactionEngine()
    let database = "DATABASE_URL=postgres://admin:hunter2@10.0.0.4:5432/prod"
    let databaseResult = engine.redact(
      database,
      enabledCategories: RedactionCategory.defaultEnabledRedactionCategories
    )
    try expect(
      databaseResult.redacted == "DATABASE_URL=[REDACTED:DATABASE_URL]",
      "expected database URL overlap to choose a stable outer redaction"
    )

    let curl = "curl -H 'Authorization: Bearer fake_bearer_token_1234567890' https://example.test"
    let curlResult = engine.redact(
      curl,
      enabledCategories: RedactionCategory.defaultEnabledRedactionCategories
    )
    try expect(curlResult.redacted.contains("curl -H"), "expected curl command context to remain")
    try expect(
      curlResult.redacted.contains("Authorization: Bearer [REDACTED:BEARER_TOKEN]"),
      "expected bearer header shape to remain readable"
    )
  }

  private static func testRedactionHandlesUnicodeRanges() throws {
    let engine = RedactionEngine()
    let emoji = "🔐 OPENAI_API_KEY=sk-test-abcdefghijklmnopqrstuvwxyz123456"
    let emojiResult = engine.redact(
      emoji,
      enabledCategories: RedactionCategory.defaultEnabledRedactionCategories
    )
    try expect(
      emojiResult.redacted == "🔐 OPENAI_API_KEY=[REDACTED:API_KEY]",
      "expected emoji before secret not to break replacement ranges"
    )

    let nonASCII = "café person@example.test résumé"
    let nonASCIIResult = engine.redact(nonASCII, enabledCategories: [.email])
    try expect(
      nonASCIIResult.redacted == "café [REDACTED:EMAIL] résumé",
      "expected non-ASCII surrounding text to remain intact"
    )
  }

  private static func testSensitiveContentPolicyDecisionsAreSafe() throws {
    let original = "OPENAI_API_KEY=sk-test-abcdefghijklmnopqrstuvwxyz123456"
    let result = RedactionEngine().redact(
      original,
      enabledCategories: RedactionCategory.defaultEnabledRedactionCategories
    )

    var policy = SensitiveContentPolicy(
      autoRedactionEnabled: false,
      storagePolicy: .storeRedacted,
      enabledCategories: RedactionCategory.defaultEnabledRedactionCategories,
      maxScanBytes: 2_000_000,
      skipLargeUnscannedClips: true
    )
    switch policy.decision(for: result) {
    case let .storeOriginal(matches):
      try expect(matches.isEmpty, "expected disabled redaction to have no sensitivity matches")
    default:
      throw CheckFailure(description: "expected disabled redaction to store original")
    }

    policy.autoRedactionEnabled = true
    let clean = RedactionResult(original: "hello", redacted: "hello", matches: [])
    switch policy.decision(for: clean) {
    case let .storeOriginal(matches):
      try expect(matches.isEmpty, "expected clean content to have no sensitivity matches")
    default:
      throw CheckFailure(description: "expected clean content to store original")
    }

    switch policy.decision(for: result) {
    case let .storeRedacted(redacted, matches):
      try expect(redacted.contains("[REDACTED:API_KEY]"), "expected redacted decision content")
      try expect(matches.count == 1, "expected one policy match")
    default:
      throw CheckFailure(description: "expected store redacted decision")
    }

    policy.storagePolicy = .skipSensitive
    switch policy.decision(for: result) {
    case .skip:
      break
    default:
      throw CheckFailure(description: "expected skip sensitive decision")
    }

    let largeResult = RedactionResult(
      original: String(repeating: "x", count: 20),
      redacted: String(repeating: "x", count: 20),
      matches: []
    )
    policy.maxScanBytes = 10
    policy.storagePolicy = .storeRedacted
    policy.skipLargeUnscannedClips = true
    switch policy.decision(for: largeResult) {
    case .skip:
      break
    default:
      throw CheckFailure(description: "expected large clip to skip when fail-closed policy is active")
    }

    policy.skipLargeUnscannedClips = false
    switch policy.decision(for: largeResult) {
    case .skip:
      break
    default:
      throw CheckFailure(description: "expected large clip to skip unless storing originals is explicit")
    }

    policy.storagePolicy = .storeOriginal
    switch policy.decision(for: largeResult) {
    case let .storeOriginal(matches):
      try expect(matches.isEmpty, "expected large original policy to have no scan matches")
    default:
      throw CheckFailure(description: "expected explicit original policy to allow large original")
    }
  }

  private static func testRedactedItemJSONExcludesOriginalSecrets() throws {
    let original = "OPENAI_API_KEY=sk-test-abcdefghijklmnopqrstuvwxyz123456"
    let result = RedactionEngine().redact(
      original,
      enabledCategories: RedactionCategory.defaultEnabledRedactionCategories
    )
    let item = ClipboardItem(
      content: result.redacted,
      firstCopiedAt: Date(timeIntervalSince1970: 100),
      lastCopiedAt: Date(timeIntervalSince1970: 100),
      sensitivity: ClipboardSensitivity(
        isSensitive: true,
        categories: result.categories,
        redactionCount: result.matches.count,
        storagePolicy: .storeRedacted,
        redactedAt: Date(timeIntervalSince1970: 100)
      )
    )

    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    let data = try encoder.encode([item])
    let json = String(decoding: data, as: UTF8.self)

    try expect(!json.contains("sk-test-abcdefghijklmnopqrstuvwxyz123456"), "history JSON must not contain original secret")
    try expect(json.contains("[REDACTED:API_KEY]"), "history JSON should contain redacted marker")
  }

  private static func testRichTextRedactionClearsOriginalRepresentations() throws {
    let secret = "sk-test-abcdefghijklmnopqrstuvwxyz123456"
    let processor = SensitiveClipboardProcessor(
      policy: SensitiveContentPolicy(
        autoRedactionEnabled: true,
        storagePolicy: .storeRedacted,
        enabledCategories: RedactionCategory.defaultEnabledRedactionCategories,
        maxScanBytes: 2_000_000,
        skipLargeUnscannedClips: true
      )
    )
    let payload = SensitiveClipboardPayload(
      kind: .richText,
      content: "OPENAI_API_KEY=\(secret)",
      richTextRepresentations: [
        ClipboardDataRepresentation(type: "public.rtf", data: Data("{\\rtf1 \(secret)}".utf8)),
        ClipboardDataRepresentation(type: "public.html", data: Data("<b>\(secret)</b>".utf8))
      ]
    )

    switch processor.process(payload: payload, observedAt: Date(timeIntervalSince1970: 100)) {
    case let .store(sanitized):
      try expect(sanitized.kind == .text, "expected sensitive rich text to become plain text")
      try expect(sanitized.content == "OPENAI_API_KEY=[REDACTED:API_KEY]", "expected rich text content to redact")
      try expect(sanitized.richTextRepresentations.isEmpty, "expected rich text representations to be cleared")

      let item = ClipboardItem(
        kind: sanitized.kind,
        content: sanitized.content,
        firstCopiedAt: Date(timeIntervalSince1970: 100),
        lastCopiedAt: Date(timeIntervalSince1970: 100),
        richTextRepresentations: sanitized.richTextRepresentations,
        sensitivity: sanitized.sensitivity
      )
      let data = try JSONEncoder().encode([item])
      let json = String(decoding: data, as: UTF8.self)
      try expect(!json.contains(secret), "encoded rich text history must not contain the original secret")
    case .skip:
      throw CheckFailure(description: "expected rich text to store sanitized plain text")
    }

    let representationOnlyPayload = SensitiveClipboardPayload(
      kind: .richText,
      content: "visible safe text",
      richTextRepresentations: [
        ClipboardDataRepresentation(type: "public.html", data: Data("<span>OPENAI_API_KEY=\(secret)</span>".utf8))
      ]
    )

    switch processor.process(payload: representationOnlyPayload, observedAt: Date(timeIntervalSince1970: 100)) {
    case let .store(sanitized):
      try expect(sanitized.kind == .text, "expected representation-only secret to force plain text")
      try expect(sanitized.content == "visible safe text", "expected safe visible text to be preserved")
      try expect(sanitized.richTextRepresentations.isEmpty, "expected unsafe rich text data to be cleared")
      try expect(sanitized.sensitivity.isSensitive, "expected representation-only secret to mark sensitivity")

      let item = ClipboardItem(
        kind: sanitized.kind,
        content: sanitized.content,
        firstCopiedAt: Date(timeIntervalSince1970: 100),
        lastCopiedAt: Date(timeIntervalSince1970: 100),
        richTextRepresentations: sanitized.richTextRepresentations,
        sensitivity: sanitized.sensitivity
      )
      let data = try JSONEncoder().encode([item])
      let json = String(decoding: data, as: UTF8.self)
      try expect(!json.contains(secret), "encoded representation-only rich text must not contain the original secret")
    case .skip:
      throw CheckFailure(description: "expected representation-only rich text to store sanitized plain text")
    }

    let utf16RepresentationPayload = SensitiveClipboardPayload(
      kind: .richText,
      content: "visible safe text",
      richTextRepresentations: [
        ClipboardDataRepresentation(
          type: "public.html",
          data: Data("<span>OPENAI_API_KEY=\(secret)</span>".utf16.map { UInt8(truncatingIfNeeded: $0) })
        )
      ]
    )

    switch processor.process(payload: utf16RepresentationPayload, observedAt: Date(timeIntervalSince1970: 100)) {
    case let .store(sanitized):
      try expect(sanitized.kind == .text, "expected undecodable rich text to downgrade to plain text")
      try expect(sanitized.content == "visible safe text", "expected visible safe text to remain")
      try expect(sanitized.richTextRepresentations.isEmpty, "expected undecodable rich text data to be cleared")
    case .skip:
      throw CheckFailure(description: "expected undecodable rich text to store sanitized plain text")
    }
  }

  private static func testSensitiveFilePathsAreSkipped() throws {
    let processor = SensitiveClipboardProcessor(
      policy: SensitiveContentPolicy(
        autoRedactionEnabled: true,
        storagePolicy: .storeRedacted,
        enabledCategories: RedactionCategory.defaultEnabledRedactionCategories,
        maxScanBytes: 2_000_000,
        skipLargeUnscannedClips: true
      )
    )
    let payload = SensitiveClipboardPayload(
      kind: .file,
      content: "passport.pdf",
      fileURLs: ["/Users/example/Desktop/person@example.test/passport.pdf"]
    )

    switch processor.process(payload: payload) {
    case .skip:
      break
    case .store:
      throw CheckFailure(description: "expected sensitive file path item to be skipped")
    }

    let sensitiveNames = [
      ".env",
      ".env.production",
      ".env.development",
      ".npmrc",
      ".netrc",
      "id_rsa",
      "id_dsa",
      "id_ecdsa",
      "id_ed25519",
      "private_key.pem",
      "credentials.json",
      "service-account.json",
      "service_account.json",
      "secrets.json",
      "firebase-adminsdk.json",
      "client.key",
      "client.p12",
      "authkey.p8",
      "vault.kdbx"
    ]

    for name in sensitiveNames {
      let filePayload = SensitiveClipboardPayload(
        kind: .file,
        content: name,
        fileURLs: ["/Users/example/Desktop/\(name)"]
      )

      switch processor.process(payload: filePayload) {
      case .skip:
        break
      case .store:
        throw CheckFailure(description: "expected sensitive filename \(name) to be skipped")
      }
    }

    let sensitiveComponents = [
      "/Users/example/.ssh/config",
      "/Users/example/.aws/credentials",
      "/Users/example/.kube/config",
      "/Users/example/.gnupg/private-keys-v1.d/key",
      "/Users/example/project/secrets/config.txt",
      "/Users/example/project/credentials/token.txt",
      "/Users/example/project/private/readme.txt"
    ]
    for path in sensitiveComponents {
      let filePayload = SensitiveClipboardPayload(
        kind: .file,
        content: URL(fileURLWithPath: path).lastPathComponent,
        fileURLs: [path]
      )

      switch processor.process(payload: filePayload) {
      case .skip:
        break
      case .store:
        throw CheckFailure(description: "expected sensitive path component \(path) to be skipped")
      }
    }

    let ordinaryPayload = SensitiveClipboardPayload(
      kind: .file,
      content: "notes.txt",
      fileURLs: ["/Users/example/Desktop/notes.txt"]
    )
    switch processor.process(payload: ordinaryPayload) {
    case .store:
      break
    case .skip:
      throw CheckFailure(description: "expected ordinary file path to be stored")
    }
  }

  @MainActor
  private static func testHistoryMigrationRedactsStoredItems() throws {
    let secret = "sk-test-abcdefghijklmnopqrstuvwxyz123456"
    let rtf = ClipboardDataRepresentation(type: "public.rtf", data: Data("{\\rtf1 \(secret)}".utf8))
    let sensitiveItem = ClipboardItem(
      kind: .richText,
      content: "OPENAI_API_KEY=\(secret)",
      firstCopiedAt: Date(timeIntervalSince1970: 100),
      lastCopiedAt: Date(timeIntervalSince1970: 100),
      richTextRepresentations: [rtf]
    )
    let fileItem = ClipboardItem(
      kind: .file,
      content: "passport.pdf",
      firstCopiedAt: Date(timeIntervalSince1970: 200),
      lastCopiedAt: Date(timeIntervalSince1970: 200),
      fileURLs: ["/Users/example/Desktop/person@example.test/passport.pdf"],
      imageData: Data([1, 2, 3]),
      imageContentType: "public.png",
      imagePixelWidth: 20,
      imagePixelHeight: 20
    )
    let persistence = InMemoryHistoryPersistence(items: [sensitiveItem, fileItem])
    let store = ClipboardHistoryStore(maxStoredItems: 10, persistence: persistence)
    let processor = SensitiveClipboardProcessor(
      policy: SensitiveContentPolicy(
        autoRedactionEnabled: true,
        storagePolicy: .storeRedacted,
        enabledCategories: RedactionCategory.defaultEnabledRedactionCategories,
        maxScanBytes: 2_000_000,
        skipLargeUnscannedClips: true
      )
    )

    let changed = store.redactSensitiveHistory(processor: processor, at: Date(timeIntervalSince1970: 300))

    try expect(changed == 2, "expected migration to update rich text and remove sensitive file path")
    try expect(store.items.count == 1, "expected sensitive file path item to be removed")
    let migrated = try require(store.items.first, "expected migrated rich text item")
    try expect(migrated.kind == .text, "expected migrated rich text to become text")
    try expect(migrated.content == "OPENAI_API_KEY=[REDACTED:API_KEY]", "expected migrated content to redact")
    try expect(migrated.redactedContent == "OPENAI_API_KEY=[REDACTED:API_KEY]", "expected migrated item to store redacted fallback")
    try expect(migrated.richTextRepresentations.isEmpty, "expected migrated rich text data to be removed")
    try expect(migrated.sensitivity.isSensitive, "expected migrated item to carry sensitivity metadata")

    let data = try JSONEncoder().encode(store.items)
    let json = String(decoding: data, as: UTF8.self)
    try expect(!json.contains(secret), "expected migrated JSON to exclude original secret")
    try expect(!json.contains("person@example.test"), "expected migrated JSON to exclude sensitive file path")
  }

  @MainActor
  private static func testHistoryMigrationCreatesBackupBeforeMutation() throws {
    let tempDirectory = URL(fileURLWithPath: NSTemporaryDirectory())
      .appendingPathComponent("ClackCoreChecks-\(UUID().uuidString)", isDirectory: true)
    defer {
      try? FileManager.default.removeItem(at: tempDirectory)
    }

    let historyURL = tempDirectory.appendingPathComponent("history.json")
    let persistence = JSONHistoryPersistence(fileURL: historyURL)
    let secret = "sk-test-abcdefghijklmnopqrstuvwxyz123456"
    let sensitiveItem = ClipboardItem(
      content: "OPENAI_API_KEY=\(secret)",
      firstCopiedAt: Date(timeIntervalSince1970: 100),
      lastCopiedAt: Date(timeIntervalSince1970: 100)
    )
    try persistence.save([sensitiveItem])

    let store = ClipboardHistoryStore(maxStoredItems: 10, persistence: persistence)
    let processor = SensitiveClipboardProcessor(
      policy: SensitiveContentPolicy(
        autoRedactionEnabled: true,
        storagePolicy: .storeRedacted,
        enabledCategories: RedactionCategory.defaultEnabledRedactionCategories,
        maxScanBytes: 2_000_000,
        skipLargeUnscannedClips: true
      )
    )

    let summary = try store.scanAndRedactSensitiveHistory(
      processor: processor,
      at: Date(timeIntervalSince1970: 300),
      backupFileName: "history.before-redaction-migration-v1.json"
    )

    let backupURL = try require(summary.backupURL, "expected migration backup URL")
    try expect(summary.scannedCount == 1, "expected one scanned item")
    try expect(summary.changedCount == 1, "expected one changed item")
    try expect(FileManager.default.fileExists(atPath: backupURL.path), "expected backup file to exist")

    let backupJSON = String(decoding: try Data(contentsOf: backupURL), as: UTF8.self)
    try expect(backupJSON.contains(secret), "expected backup to preserve pre-migration fake secret")

    let currentJSON = String(decoding: try Data(contentsOf: historyURL), as: UTF8.self)
    try expect(!currentJSON.contains(secret), "expected migrated history to exclude original fake secret")
    try expect(currentJSON.contains("[REDACTED:API_KEY]"), "expected migrated history to contain redacted marker")
  }

  private static func testStoreOriginalMarksSensitivity() throws {
    let processor = SensitiveClipboardProcessor(
      policy: SensitiveContentPolicy(
        autoRedactionEnabled: true,
        storagePolicy: .storeOriginal,
        enabledCategories: RedactionCategory.defaultEnabledRedactionCategories,
        maxScanBytes: 2_000_000,
        skipLargeUnscannedClips: true
      )
    )
    let original = "OPENAI_API_KEY=sk-test-abcdefghijklmnopqrstuvwxyz123456"

    switch processor.process(payload: SensitiveClipboardPayload(kind: .text, content: original)) {
    case let .store(payload):
      try expect(payload.content == original, "expected explicit original policy to keep original content")
      try expect(payload.redactedContent == "OPENAI_API_KEY=[REDACTED:API_KEY]", "expected explicit original policy to store redacted fallback")
      try expect(payload.sensitivity.isSensitive, "expected original-stored sensitive item to be marked sensitive")
      try expect(payload.sensitivity.categories.contains(.apiKey), "expected API key category")
      try expect(payload.sensitivity.redactionCount > 0, "expected sensitivity count")
      try expect(payload.sensitivity.storagePolicy == .storeOriginal, "expected original storage policy metadata")
    case .skip:
      throw CheckFailure(description: "expected storeOriginal policy to store marked payload")
    }
  }

  private static func testSensitiveOriginalDisplayIsSafe() throws {
    let secret = "OPENAI_API_KEY=sk-test-abcdefghijklmnopqrstuvwxyz123456"
    let item = ClipboardItem(
      content: secret,
      firstCopiedAt: Date(timeIntervalSince1970: 100),
      lastCopiedAt: Date(timeIntervalSince1970: 100),
      redactedContent: "OPENAI_API_KEY=[REDACTED:API_KEY]",
      sensitivity: ClipboardSensitivity(
        isSensitive: true,
        categories: [.apiKey],
        redactionCount: 1,
        storagePolicy: .storeOriginal,
        redactedAt: nil
      )
    )
    let legacyItemWithoutFallback = ClipboardItem(
      content: secret,
      firstCopiedAt: Date(timeIntervalSince1970: 100),
      lastCopiedAt: Date(timeIntervalSince1970: 100),
      sensitivity: ClipboardSensitivity(
        isSensitive: true,
        categories: [.apiKey],
        redactionCount: 1,
        storagePolicy: .storeOriginal,
        redactedAt: nil
      )
    )

    try expect(ClipboardDisplayPolicy.safePreview(for: item) == "OPENAI_API_KEY=[REDACTED:API_KEY]", "expected safe sensitive preview to use redacted fallback")
    try expect(ClipboardDisplayPolicy.safePreview(for: legacyItemWithoutFallback) == "[Sensitive original stored]", "expected legacy sensitive preview to hide original")
    try expect(!ClipboardDisplayPolicy.safeDetailText(for: item).contains(secret), "expected safe detail to hide original")
    try expect(ClipboardDisplayPolicy.safeMenuBarPreview(for: item) == "[Redacted]", "expected menu bar to hide sensitive content")
    try expect(!item.matches(secret), "expected sensitive original search to avoid raw secret content")
    try expect(item.matches("Sensitive original stored"), "expected sensitive original search to use safe marker")
  }

  private static func testRestoreResolverHonorsRedactionModes() throws {
    let resolver = ClipboardRestoreResolver(
      enabledCategories: RedactionCategory.defaultEnabledRedactionCategories
    )
    let secret = "OPENAI_API_KEY=sk-test-abcdefghijklmnopqrstuvwxyz123456"
    let redactedOnlyItem = ClipboardItem(
      content: "OPENAI_API_KEY=[REDACTED:API_KEY]",
      firstCopiedAt: Date(timeIntervalSince1970: 100),
      lastCopiedAt: Date(timeIntervalSince1970: 100),
      sensitivity: ClipboardSensitivity(
        isSensitive: true,
        categories: [.apiKey],
        redactionCount: 1,
        storagePolicy: .storeRedacted,
        redactedAt: Date(timeIntervalSince1970: 100)
      )
    )
    let originalStoredItem = ClipboardItem(
      content: secret,
      firstCopiedAt: Date(timeIntervalSince1970: 100),
      lastCopiedAt: Date(timeIntervalSince1970: 100),
      redactedContent: "OPENAI_API_KEY=[REDACTED:API_KEY]",
      sensitivity: ClipboardSensitivity(
        isSensitive: true,
        categories: [.apiKey],
        redactionCount: 1,
        storagePolicy: .storeOriginal,
        redactedAt: nil
      )
    )
    let rtf = ClipboardDataRepresentation(type: "public.rtf", data: Data("{\\rtf1 \(secret)}".utf8))
    let richTextItem = ClipboardItem(
      kind: .richText,
      content: secret,
      firstCopiedAt: Date(timeIntervalSince1970: 100),
      lastCopiedAt: Date(timeIntervalSince1970: 100),
      richTextRepresentations: [rtf]
    )
    let imageItem = ClipboardItem(
      kind: .image,
      content: "Image",
      firstCopiedAt: Date(timeIntervalSince1970: 100),
      lastCopiedAt: Date(timeIntervalSince1970: 100),
      imageData: Data([1, 2, 3])
    )

    let redactedOnlyPayload = try resolver.payload(
      for: redactedOnlyItem,
      request: ClipboardRestoreRequest()
    )
    try expect(redactedOnlyPayload.content == "OPENAI_API_KEY=[REDACTED:API_KEY]", "expected safeDefault to restore stored redacted content")

    let safeOriginalPayload = try resolver.payload(
      for: originalStoredItem,
      request: ClipboardRestoreRequest()
    )
    try expect(!safeOriginalPayload.content.contains(secret), "expected safeDefault to avoid sensitive original")
    try expect(safeOriginalPayload.content == "OPENAI_API_KEY=[REDACTED:API_KEY]", "expected safeDefault to restore redacted original")

    let disabledCategoryResolver = ClipboardRestoreResolver(enabledCategories: [])
    let disabledCategoryPayload = try disabledCategoryResolver.payload(
      for: originalStoredItem,
      request: ClipboardRestoreRequest()
    )
    try expect(
      disabledCategoryPayload.content == "OPENAI_API_KEY=[REDACTED:API_KEY]",
      "expected stored sensitivity metadata to force safe redaction even if category preferences change"
    )

    let forcedPayload = try resolver.payload(
      for: richTextItem,
      request: ClipboardRestoreRequest(redactionMode: .forceRedacted)
    )
    try expect(forcedPayload.kind == .text, "expected forceRedacted rich text to restore plain text")
    try expect(forcedPayload.richTextRepresentations.isEmpty, "expected forceRedacted to drop rich text representations")
    try expect(!forcedPayload.content.contains(secret), "expected forceRedacted rich text content to redact")

    let originalPayload = try resolver.payload(
      for: originalStoredItem,
      request: ClipboardRestoreRequest(redactionMode: .requestOriginal)
    )
    try expect(originalPayload.content == secret, "expected requestOriginal to restore explicit stored original")

    do {
      _ = try resolver.payload(
        for: imageItem,
        request: ClipboardRestoreRequest(redactionMode: .forceRedacted)
      )
      throw CheckFailure(description: "expected image forceRedacted to be unavailable")
    } catch ClipboardRestoreError.redactedRestoreUnavailableForItemKind {
      // Expected.
    }
  }

  private static func testRestoreResolverFailsClosedForSensitiveMetadata() throws {
    let resolver = ClipboardRestoreResolver(enabledCategories: [])
    let rawSensitiveContent = "legacy secret value that old metadata marked sensitive"
    let legacySensitiveItem = ClipboardItem(
      content: rawSensitiveContent,
      firstCopiedAt: Date(timeIntervalSince1970: 100),
      lastCopiedAt: Date(timeIntervalSince1970: 100),
      sensitivity: ClipboardSensitivity(
        isSensitive: true,
        categories: [.apiKey],
        redactionCount: 1,
        storagePolicy: .storeOriginal,
        redactedAt: nil
      )
    )
    let accidentallyRawRedactedItem = ClipboardItem(
      content: rawSensitiveContent,
      firstCopiedAt: Date(timeIntervalSince1970: 100),
      lastCopiedAt: Date(timeIntervalSince1970: 100),
      sensitivity: ClipboardSensitivity(
        isSensitive: true,
        categories: [.apiKey],
        redactionCount: 1,
        storagePolicy: .storeRedacted,
        redactedAt: Date(timeIntervalSince1970: 100)
      )
    )

    let legacyPayload = try resolver.payload(
      for: legacySensitiveItem,
      request: ClipboardRestoreRequest()
    )
    try expect(legacyPayload.content == "[Sensitive clipboard item redacted]", "expected legacy sensitive item to fail closed without fallback")
    try expect(!legacyPayload.content.contains(rawSensitiveContent), "expected legacy sensitive item not to leak raw content")

    let rawRedactedPayload = try resolver.payload(
      for: accidentallyRawRedactedItem,
      request: ClipboardRestoreRequest()
    )
    try expect(rawRedactedPayload.content == "[Sensitive clipboard item redacted]", "expected inconsistent redacted item to fail closed")

    do {
      _ = try resolver.payload(
        for: accidentallyRawRedactedItem,
        request: ClipboardRestoreRequest(redactionMode: .requestOriginal)
      )
      throw CheckFailure(description: "expected requestOriginal to be unavailable for redacted-only metadata")
    } catch ClipboardRestoreError.originalRestoreUnavailableInV1 {
      // Expected.
    }
  }

  private static func testStandaloneProviderTokensRedact() throws {
    let engine = RedactionEngine()
    func token(_ parts: String...) -> String {
      parts.joined()
    }
    let cases: [String] = [
      token("sk", "-proj-", "abcdefghijklmnopqrstuvwxyz1234567890"),
      token("sk", "-proj-", "abc123abc123abc123abc123abc123abc123"),
      token("sk", "-svcacct-", "abcdefghijklmnopqrstuvwxyz1234567890"),
      token("sk", "-ant-", "abcdefghijklmnopqrstuvwxyz1234567890"),
      token("sk", "-ant-api03-", "abc123abc123abc123abc123abc123abc123"),
      token("sk", "-", "abcdefghijklmnopqrstuvwxyz1234567890ABCDEFGHIJ"),
      token("AI", "za", "abcdefghijklmnopqrstuvwxyz1234567890"),
      token("npm", "_", "abcdefghijklmnopqrstuvwxyz1234567890"),
      token("glpat", "-", "abcdefghijklmnopqrstuvwxyz1234567890"),
      token("sk", "_live_", "abcdefghijklmnopqrstuvwxyz123456"),
      token("xo", "xb-", "1234567890-", "abcdefghijklmnopqrstuvwxyz")
    ]

    for token in cases {
      let result = engine.redact(token, enabledCategories: RedactionCategory.defaultEnabledRedactionCategories)
      try expect(result.redacted == "[REDACTED:API_KEY]", "expected standalone provider token to redact: \(token.prefix(8))")
    }

    let bearerCases = [
      "Authorization: Bearer abc123abc123abc123abc123abc123abc123",
      "Bearer abc123abc123abc123abc123abc123abc123"
    ]
    for value in bearerCases {
      let result = engine.redact(value, enabledCategories: RedactionCategory.defaultEnabledRedactionCategories)
      try expect(result.redacted.contains("[REDACTED:BEARER_TOKEN]"), "expected bearer token to redact")
      try expect(!result.redacted.contains("abc123abc123abc123abc123abc123abc123"), "expected bearer secret to be removed")
    }

    let validJWT = "eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.signatureABC123"
    try expect(
      engine.redact(validJWT, enabledCategories: RedactionCategory.defaultEnabledRedactionCategories).redacted == "[REDACTED:JWT]",
      "expected valid JSON JWT to redact"
    )

    let falsePositives = [
      "aaaa.bbbb.cccc",
      "Version 1.2.3",
      "archive.release.notes.txt",
      "sk-123",
      "550e8400-e29b-41d4-a716-446655440000"
    ]
    for value in falsePositives {
      try expect(
        engine.redact(value, enabledCategories: RedactionCategory.defaultEnabledRedactionCategories).redacted == value,
        "expected dotted false positive to remain: \(value)"
      )
    }
  }

  private static func expect(
    _ condition: @autoclosure () -> Bool,
    _ message: String
  ) throws {
    guard condition() else {
      throw CheckFailure(description: message)
    }
  }

  private static func require<T>(
    _ value: T?,
    _ message: String
  ) throws -> T {
    guard let value else {
      throw CheckFailure(description: message)
    }

    return value
  }
}
