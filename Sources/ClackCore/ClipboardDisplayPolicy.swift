import Foundation

public struct ClipboardDisplayPolicy: Sendable {
  public static func safePreview(for item: ClipboardItem) -> String {
    if item.sensitivity.isSensitive, item.redactedContent == nil, !item.content.contains("[REDACTED:") {
      return item.storesSensitiveOriginal ? "[Sensitive original stored]" : "[Redacted]"
    }

    if item.storesSensitiveOriginal {
      return redactedText(for: item) ?? "[Sensitive original stored]"
    }

    return item.preview
  }

  public static func safeDetailText(for item: ClipboardItem) -> String {
    if item.sensitivity.isSensitive, item.redactedContent == nil, !item.content.contains("[REDACTED:") {
      return item.storesSensitiveOriginal
        ? "Sensitive original hidden. Copy or paste the redacted version unless original restore is explicitly confirmed."
        : "Sensitive clipboard item hidden because no redacted fallback is available."
    }

    if item.storesSensitiveOriginal {
      return redactedText(for: item)
        ?? "Sensitive original hidden. Copy or paste the redacted version unless original restore is explicitly confirmed."
    }

    return item.detailText
  }

  public static func safeMenuBarPreview(for item: ClipboardItem?) -> String? {
    guard let item else {
      return nil
    }

    if item.sensitivity.isSensitive {
      return "[Redacted]"
    }

    let preview = item.preview.trimmingCharacters(in: .whitespacesAndNewlines)
    return preview.isEmpty ? nil : String(preview.prefix(28))
  }

  private static func redactedText(for item: ClipboardItem) -> String? {
    let redactedContent = item.redactedContent?.trimmingCharacters(in: .whitespacesAndNewlines)
    return redactedContent?.isEmpty == false ? redactedContent : nil
  }
}
