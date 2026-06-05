import ClackCore
import AppKit
import SwiftUI

struct PrivacyPreferencesPane: View {
  @ObservedObject var preferences: ClackPreferences
  @ObservedObject var store: ClipboardHistoryStore
  @ObservedObject var runtimeStatus: ClackRuntimeStatus

  @State private var migrationMessage: String?

  private let visibleCategories = RedactionCategory.allCases.filter {
    $0 != .personalName && $0 != .address
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 14) {
        HStack(alignment: .top, spacing: 12) {
          PreferenceLabel("Auto-redaction")

          VStack(alignment: .leading, spacing: 6) {
            Toggle("Detect sensitive clipboard content", isOn: $preferences.autoRedactionEnabled)

          Text("Clack scans text locally and stores sanitized content when redacted-only storage is enabled.")
              .font(.callout)
              .foregroundStyle(.secondary)
          }
          .toggleStyle(.checkbox)
        }

        PreferenceDivider()

        VStack(alignment: .leading, spacing: 8) {
          HStack {
            PreferenceLabel("Storage behavior")

            Picker("", selection: storagePolicyBinding) {
              ForEach(SensitiveContentStoragePolicy.allCases) { policy in
                Text(policy.displayName).tag(policy)
              }
            }
            .labelsHidden()
            .frame(width: 260)
            .accessibilityLabel("Redaction storage behavior")
          }

          Text(storagePolicyHelp)
            .font(.callout)
            .foregroundStyle(preferences.redactionStoragePolicy == .storeOriginal ? .orange : .secondary)
            .padding(.leading, 124)
        }

        PreferenceDivider()

        HStack(alignment: .top, spacing: 12) {
          PreferenceLabel("Categories")

          VStack(alignment: .leading, spacing: 6) {
            LazyVGrid(
              columns: [
                GridItem(.flexible(), alignment: .leading),
                GridItem(.flexible(), alignment: .leading)
              ],
              alignment: .leading,
              spacing: 6
            ) {
              ForEach(visibleCategories) { category in
                Toggle(category.displayName, isOn: binding(for: category))
                  .toggleStyle(.checkbox)
              }
            }

            HStack(spacing: 8) {
              Button("Enable defaults") {
                preferences.resetRedactionCategories()
              }

              Button("Disable IP addresses") {
                preferences.disableRedactionCategory(.ipAddress)
              }
              .buttonStyle(.link)
            }
          }
        }

        PreferenceDivider()

        VStack(alignment: .leading, spacing: 8) {
          Toggle("Show redaction badges in history", isOn: $preferences.showRedactionBadges)
          Toggle("Convert redacted rich text to plain text", isOn: $preferences.redactRichTextAsPlainText)
          Toggle("Skip large clips that cannot be scanned safely", isOn: $preferences.skipLargeUnscannedClips)

          NumberRow(
            title: "Max scan bytes",
            value: Binding(
              get: { preferences.maxRedactionScanBytes },
              set: { preferences.maxRedactionScanBytes = ClackPreferences.clampedRedactionScanBytes($0) }
            ),
            range: ClackPreferences.minimumRedactionScanBytes...ClackPreferences.maximumRedactionScanBytes,
            step: 100_000
          )
        }
        .toggleStyle(.checkbox)
        .padding(.leading, 124)

        PreferenceDivider()

        HStack(alignment: .top, spacing: 12) {
          PreferenceLabel("History")

          VStack(alignment: .leading, spacing: 7) {
            Button("Scan stored history") {
              scanStoredHistory()
            }

            if let migrationMessage = runtimeStatus.redactionMigrationMessage ?? migrationMessage {
              Text(migrationMessage)
                .font(.callout)
                .foregroundStyle(.secondary)
            }
          }
        }
      }
      .preferencePaneWidth()
    }
  }

  private var storagePolicyHelp: String {
    switch preferences.redactionStoragePolicy {
    case .storeOriginal:
      "Keep originals stores sensitive clipboard text in local history. Clack still marks those items sensitive and uses redacted copy/paste by default."
    case .storeRedacted:
      "Clack saves the sanitized version and does not keep the original sensitive value."
    case .skipSensitive:
      "Clack skips clipboard items when sensitive data is detected."
    }
  }

  private var storagePolicyBinding: Binding<SensitiveContentStoragePolicy> {
    Binding(
      get: { preferences.redactionStoragePolicy },
      set: { policy in
        guard policy == .storeOriginal else {
          preferences.redactionStoragePolicy = policy
          return
        }

        guard confirmStoreOriginalPolicy() else {
          return
        }

        preferences.redactionStoragePolicy = policy
      }
    )
  }

  private func confirmStoreOriginalPolicy() -> Bool {
    let alert = NSAlert()
    alert.messageText = "Keep original sensitive text?"
    alert.informativeText =
      "This stores unredacted sensitive clipboard text in local history. Clack will mark those items sensitive and use redacted copy/paste by default."
    alert.alertStyle = .warning
    alert.addButton(withTitle: "Keep Originals")
    alert.addButton(withTitle: "Cancel")
    return alert.runModal() == .alertFirstButtonReturn
  }

  private func binding(for category: RedactionCategory) -> Binding<Bool> {
    Binding(
      get: { preferences.enabledRedactionCategories.contains(category) },
      set: { preferences.setRedactionCategory(category, enabled: $0) }
    )
  }

  private func scanStoredHistory() {
    let processor = SensitiveClipboardProcessor(
      policy: preferences.sensitiveContentPolicy,
      redactRichTextAsPlainText: preferences.redactRichTextAsPlainText
    )
    let message: String
    do {
      let summary = try store.scanAndRedactSensitiveHistory(
        processor: processor,
        backupFileName: "history.before-manual-redaction-scan.json"
      )
      preferences.redactionMigrationVersion = ClackPreferences.currentRedactionMigrationVersion
      message = "Scanned \(summary.scannedCount) items. Redacted \(summary.redactedCount). Skipped \(summary.skippedCount)."
    } catch {
      message = "Stored history scan could not finish. Existing history was left unchanged."
    }
    migrationMessage = message
    runtimeStatus.redactionMigrationMessage = message
  }
}
