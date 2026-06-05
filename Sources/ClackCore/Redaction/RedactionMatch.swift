import Foundation

public struct RedactionMatch: Codable, Hashable, Sendable {
  public var category: RedactionCategory
  public var rangeLocation: Int
  public var rangeLength: Int
  public var replacement: String
  public var confidence: Double

  public init(
    category: RedactionCategory,
    rangeLocation: Int,
    rangeLength: Int,
    replacement: String,
    confidence: Double
  ) {
    self.category = category
    self.rangeLocation = rangeLocation
    self.rangeLength = rangeLength
    self.replacement = replacement
    self.confidence = min(max(confidence, 0), 1)
  }

  init(
    category: RedactionCategory,
    range: NSRange,
    replacement: String? = nil,
    confidence: Double
  ) {
    self.init(
      category: category,
      rangeLocation: range.location,
      rangeLength: range.length,
      replacement: replacement ?? "[REDACTED:\(category.replacementLabel)]",
      confidence: confidence
    )
  }

  public var nsRange: NSRange {
    NSRange(location: rangeLocation, length: rangeLength)
  }
}

public struct RedactionResult: Sendable {
  public let original: String
  public let redacted: String
  public let matches: [RedactionMatch]

  public init(original: String, redacted: String, matches: [RedactionMatch]) {
    self.original = original
    self.redacted = redacted
    self.matches = matches
  }

  public var containsSensitiveData: Bool {
    !matches.isEmpty
  }

  public var categories: [RedactionCategory] {
    Array(Set(matches.map(\.category))).sorted { $0.rawValue < $1.rawValue }
  }
}

public enum SensitiveContentStoragePolicy: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
  case storeOriginal
  case storeRedacted
  case skipSensitive

  public var id: String { rawValue }

  public var displayName: String {
    switch self {
    case .storeOriginal: "Keep original"
    case .storeRedacted: "Store redacted version only"
    case .skipSensitive: "Never store sensitive clips"
    }
  }
}

public enum SensitiveContentDecision: Equatable, Sendable {
  case storeOriginal(matches: [RedactionMatch])
  case storeRedacted(String, matches: [RedactionMatch])
  case skip(reason: String, matches: [RedactionMatch])
}

public struct ClipboardSensitivity: Codable, Hashable, Sendable {
  public var isSensitive: Bool
  public var categories: [RedactionCategory]
  public var redactionCount: Int
  public var storagePolicy: SensitiveContentStoragePolicy
  public var redactedAt: Date?

  public init(
    isSensitive: Bool,
    categories: [RedactionCategory],
    redactionCount: Int,
    storagePolicy: SensitiveContentStoragePolicy,
    redactedAt: Date?
  ) {
    self.isSensitive = isSensitive
    self.categories = categories
    self.redactionCount = max(0, redactionCount)
    self.storagePolicy = storagePolicy
    self.redactedAt = redactedAt
  }

  public static let none = ClipboardSensitivity(
    isSensitive: false,
    categories: [],
    redactionCount: 0,
    storagePolicy: .storeOriginal,
    redactedAt: nil
  )

  public var categoryDisplaySummary: String {
    categories.map(\.displayName).joined(separator: ", ")
  }
}
