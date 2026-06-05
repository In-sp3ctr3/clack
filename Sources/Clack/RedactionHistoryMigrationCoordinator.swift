import ClackCore
import Foundation

@MainActor
struct RedactionHistoryMigrationCoordinator {
  let preferences: ClackPreferences
  let store: ClipboardHistoryStore

  func runIfNeeded() throws -> RedactionHistoryScanSummary? {
    guard preferences.redactionMigrationVersion < ClackPreferences.currentRedactionMigrationVersion else {
      return nil
    }

    guard preferences.autoRedactionEnabled else {
      return nil
    }

    let processor = SensitiveClipboardProcessor(
      policy: preferences.sensitiveContentPolicy,
      redactRichTextAsPlainText: preferences.redactRichTextAsPlainText
    )
    let summary = try store.scanAndRedactSensitiveHistory(
      processor: processor,
      backupFileName: "history.before-redaction-migration-v1.json"
    )
    preferences.redactionMigrationVersion = ClackPreferences.currentRedactionMigrationVersion
    return summary
  }
}
