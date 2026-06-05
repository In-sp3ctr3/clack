import Foundation

public struct SensitiveContentPolicy: Sendable {
  public var autoRedactionEnabled: Bool
  public var storagePolicy: SensitiveContentStoragePolicy
  public var enabledCategories: Set<RedactionCategory>
  public var maxScanBytes: Int
  public var skipLargeUnscannedClips: Bool

  public init(
    autoRedactionEnabled: Bool,
    storagePolicy: SensitiveContentStoragePolicy,
    enabledCategories: Set<RedactionCategory>,
    maxScanBytes: Int,
    skipLargeUnscannedClips: Bool
  ) {
    self.autoRedactionEnabled = autoRedactionEnabled
    self.storagePolicy = storagePolicy
    self.enabledCategories = enabledCategories
    self.maxScanBytes = max(1, maxScanBytes)
    self.skipLargeUnscannedClips = skipLargeUnscannedClips
  }

  public func decision(for result: RedactionResult) -> SensitiveContentDecision {
    guard autoRedactionEnabled else {
      return .storeOriginal(matches: [])
    }

    guard result.original.utf8.count <= maxScanBytes else {
      if skipLargeUnscannedClips || storagePolicy != .storeOriginal {
        return .skip(reason: "Clip exceeded safe redaction scan limit.", matches: [])
      }
      return .storeOriginal(matches: [])
    }

    guard result.containsSensitiveData else {
      return .storeOriginal(matches: [])
    }

    switch storagePolicy {
    case .storeOriginal:
      return .storeOriginal(matches: result.matches)
    case .storeRedacted:
      return .storeRedacted(result.redacted, matches: result.matches)
    case .skipSensitive:
      return .skip(reason: "Sensitive data detected.", matches: result.matches)
    }
  }
}

public struct SensitiveClipboardPayload: Sendable {
  public var kind: ClipboardItemKind
  public var content: String
  public var fileURLs: [String]
  public var richTextRepresentations: [ClipboardDataRepresentation]
  public var redactedContent: String?
  public var sensitivity: ClipboardSensitivity

  public init(
    kind: ClipboardItemKind,
    content: String,
    fileURLs: [String] = [],
    richTextRepresentations: [ClipboardDataRepresentation] = [],
    redactedContent: String? = nil,
    sensitivity: ClipboardSensitivity = .none
  ) {
    self.kind = kind
    self.content = content
    self.fileURLs = fileURLs
    self.richTextRepresentations = richTextRepresentations
    self.redactedContent = redactedContent
    self.sensitivity = sensitivity
  }

  public var contentForRedaction: String {
    switch kind {
    case .text, .image:
      content
    case .richText:
      ([content] + richTextRepresentations.compactMap { representation in
        String(data: representation.data, encoding: .utf8)
      }).joined(separator: "\n")
    case .file:
      (fileURLs + [content]).joined(separator: "\n")
    }
  }
}

public enum SensitiveClipboardProcessingDecision: Sendable {
  case store(SensitiveClipboardPayload)
  case skip(reason: String)
}

public struct SensitiveClipboardProcessor: Sendable {
  public var engine: RedactionEngine
  public var policy: SensitiveContentPolicy
  public var redactRichTextAsPlainText: Bool

  public init(
    engine: RedactionEngine = RedactionEngine(),
    policy: SensitiveContentPolicy,
    redactRichTextAsPlainText: Bool = true
  ) {
    self.engine = engine
    self.policy = policy
    self.redactRichTextAsPlainText = redactRichTextAsPlainText
  }

  public func process(
    payload: SensitiveClipboardPayload,
    observedAt: Date = Date()
  ) -> SensitiveClipboardProcessingDecision {
    guard policy.autoRedactionEnabled else {
      return .store(payload)
    }

    if
      payload.kind == .file,
      policy.enabledCategories.contains(.sensitiveFilePath),
      payload.fileURLs.contains(where: SensitiveFilePathDetector.isSensitive)
    {
      return .skip(reason: "Sensitive file path detected.")
    }

    let textToScan = payload.contentForRedaction
    guard textToScan.utf8.count <= policy.maxScanBytes else {
      if policy.skipLargeUnscannedClips || policy.storagePolicy != .storeOriginal {
        return .skip(reason: "Clip exceeded safe redaction scan limit.")
      }
      return .store(payload)
    }

    let result = engine.redact(
      textToScan,
      enabledCategories: policy.enabledCategories
    )

    if
      payload.kind == .richText,
      !result.containsSensitiveData,
      policy.storagePolicy != .storeOriginal
    {
      guard redactRichTextAsPlainText else {
        return .skip(reason: "Rich text cannot be safely stored without plain-text sanitization.")
      }

      var sanitized = payload
      sanitized.kind = .text
      sanitized.richTextRepresentations = []
      return .store(sanitized)
    }

    switch policy.decision(for: result) {
    case let .storeOriginal(matches):
      guard !matches.isEmpty else {
        return .store(payload)
      }

      var marked = payload
      marked.redactedContent = result.redacted
      marked.sensitivity = ClipboardSensitivity(
        isSensitive: true,
        categories: result.categories,
        redactionCount: matches.count,
        storagePolicy: .storeOriginal,
        redactedAt: nil
      )
      return .store(marked)
    case let .storeRedacted(redacted, matches):
      guard !matches.isEmpty else {
        return .store(payload)
      }

      switch payload.kind {
      case .file:
        return .skip(reason: "Sensitive file path detected.")
      case .text, .richText, .image:
        var sanitized = payload
        sanitized.sensitivity = ClipboardSensitivity(
          isSensitive: true,
          categories: result.categories,
          redactionCount: matches.count,
          storagePolicy: .storeRedacted,
          redactedAt: observedAt
        )

        if payload.kind == .richText {
          guard redactRichTextAsPlainText else {
            return .skip(reason: "Sensitive rich text requires sanitized plain-text storage.")
          }

          let visibleResult = engine.redact(
            payload.content,
            enabledCategories: policy.enabledCategories
          )
          sanitized.kind = .text
          sanitized.content = visibleResult.redacted
          sanitized.redactedContent = visibleResult.redacted
          sanitized.richTextRepresentations = []
        } else {
          sanitized.content = redacted
          sanitized.redactedContent = redacted
        }

        return .store(sanitized)
      }
    case let .skip(reason, _):
      return .skip(reason: reason)
    }
  }
}
