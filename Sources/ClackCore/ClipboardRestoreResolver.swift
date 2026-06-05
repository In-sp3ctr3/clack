import Foundation

public enum ClipboardRedactionRestoreMode: String, Codable, Hashable, Sendable {
  case safeDefault
  case forceRedacted
  case requestOriginal
}

public struct ClipboardRestoreRequest: Sendable {
  public var plainTextOnly: Bool
  public var redactionMode: ClipboardRedactionRestoreMode

  public init(
    plainTextOnly: Bool = false,
    redactionMode: ClipboardRedactionRestoreMode = .safeDefault
  ) {
    self.plainTextOnly = plainTextOnly
    self.redactionMode = redactionMode
  }
}

public struct ClipboardRestorePayload: Sendable {
  public var kind: ClipboardItemKind
  public var content: String
  public var fileURLs: [String]
  public var richTextRepresentations: [ClipboardDataRepresentation]
  public var imageData: Data?
  public var imageContentType: String?

  public init(
    kind: ClipboardItemKind,
    content: String,
    fileURLs: [String] = [],
    richTextRepresentations: [ClipboardDataRepresentation] = [],
    imageData: Data? = nil,
    imageContentType: String? = nil
  ) {
    self.kind = kind
    self.content = content
    self.fileURLs = fileURLs
    self.richTextRepresentations = richTextRepresentations
    self.imageData = imageData
    self.imageContentType = imageContentType
  }
}

public enum ClipboardRestoreError: Error, Equatable, Sendable {
  case originalRestoreUnavailableInV1
  case redactedRestoreUnavailableForItemKind
}

public struct ClipboardRestoreResolver: Sendable {
  public var redactionEngine: RedactionEngine
  public var enabledCategories: Set<RedactionCategory>

  public init(
    redactionEngine: RedactionEngine = RedactionEngine(),
    enabledCategories: Set<RedactionCategory>
  ) {
    self.redactionEngine = redactionEngine
    self.enabledCategories = enabledCategories
  }

  public func payload(
    for item: ClipboardItem,
    request: ClipboardRestoreRequest
  ) throws -> ClipboardRestorePayload {
    switch request.redactionMode {
    case .safeDefault:
      if item.sensitivity.isSensitive {
        return try redactedPayload(for: item)
      }
      return normalPayload(for: item, plainTextOnly: request.plainTextOnly)
    case .forceRedacted:
      return try redactedPayload(for: item)
    case .requestOriginal:
      guard !item.sensitivity.isSensitive || item.storesSensitiveOriginal else {
        throw ClipboardRestoreError.originalRestoreUnavailableInV1
      }
      return normalPayload(for: item, plainTextOnly: request.plainTextOnly)
    }
  }

  public func canForceRedact(_ item: ClipboardItem) -> Bool {
    switch item.kind {
    case .text, .richText:
      true
    case .file, .image:
      false
    }
  }

  private func normalPayload(
    for item: ClipboardItem,
    plainTextOnly: Bool
  ) -> ClipboardRestorePayload {
    switch item.kind {
    case .text:
      ClipboardRestorePayload(kind: .text, content: item.content)
    case .richText:
      ClipboardRestorePayload(
        kind: .richText,
        content: item.content,
        richTextRepresentations: plainTextOnly ? [] : item.richTextRepresentations
      )
    case .file:
      ClipboardRestorePayload(kind: .file, content: item.content, fileURLs: item.fileURLs)
    case .image:
      ClipboardRestorePayload(
        kind: .image,
        content: item.content,
        imageData: item.imageData,
        imageContentType: item.imageContentType
      )
    }
  }

  private func redactedPayload(for item: ClipboardItem) throws -> ClipboardRestorePayload {
    guard canForceRedact(item) else {
      throw ClipboardRestoreError.redactedRestoreUnavailableForItemKind
    }

    if
      let redactedContent = item.redactedContent?.trimmingCharacters(in: .whitespacesAndNewlines),
      !redactedContent.isEmpty
    {
      return ClipboardRestorePayload(kind: .text, content: redactedContent)
    }

    let result = redactionEngine.redact(
      item.content,
      enabledCategories: effectiveRedactionCategories(for: item)
    )
    if item.sensitivity.isSensitive, result.matches.isEmpty {
      return ClipboardRestorePayload(kind: .text, content: "[Sensitive clipboard item redacted]")
    }

    return ClipboardRestorePayload(kind: .text, content: result.redacted)
  }

  private func effectiveRedactionCategories(for item: ClipboardItem) -> Set<RedactionCategory> {
    guard item.sensitivity.isSensitive else {
      return enabledCategories
    }

    var categories = enabledCategories
    if item.sensitivity.categories.isEmpty {
      categories.formUnion(RedactionCategory.defaultEnabledRedactionCategories)
    } else {
      categories.formUnion(item.sensitivity.categories)
    }
    return categories
  }
}
