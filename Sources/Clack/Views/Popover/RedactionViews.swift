import ClackCore
import SwiftUI

struct RedactionBadgeView: View {
  let count: Int

  var body: some View {
    Text(count > 1 ? "\(count) hidden" : "Redacted")
      .font(.system(size: 10, weight: .semibold))
      .foregroundStyle(.white)
      .lineLimit(1)
      .padding(.horizontal, 6)
      .padding(.vertical, 2)
      .background(Color.red.opacity(0.82), in: Capsule())
      .accessibilityLabel(count > 1 ? "\(count) redacted values" : "Redacted")
  }
}

struct RedactionDetailSummaryView: View {
  let sensitivity: ClipboardSensitivity

  var body: some View {
    VStack(alignment: .leading, spacing: 7) {
      RedactionDetailRow(title: "Sensitive content", value: redactionStatus)
      RedactionDetailRow(title: "Categories", value: sensitivity.categoryDisplaySummary)
      if let redactedAt = sensitivity.redactedAt {
        RedactionDetailRow(title: "Redacted at", value: detailDateFormatter.string(from: redactedAt))
      }
    }
  }

  private var redactionStatus: String {
    switch sensitivity.storagePolicy {
    case .storeOriginal:
      "Original stored"
    case .storeRedacted:
      "Original not stored"
    case .skipSensitive:
      "Skipped sensitive clip"
    }
  }
}

private struct RedactionDetailRow: View {
  let title: String
  let value: String

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 8) {
      Text(title)
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(.secondary)
        .frame(width: 102, alignment: .leading)

      Text(value.isEmpty ? "Redacted" : value)
        .font(.system(size: 12))
        .foregroundStyle(.primary)
        .lineLimit(2)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
  }
}

private let detailDateFormatter: DateFormatter = {
  let formatter = DateFormatter()
  formatter.dateStyle = .medium
  formatter.timeStyle = .short
  return formatter
}()
