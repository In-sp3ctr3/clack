import Foundation

public struct RedactionRule: Sendable {
  public let category: RedactionCategory
  private let matcher: @Sendable (String) -> [RedactionMatch]

  public init(
    category: RedactionCategory,
    matcher: @escaping @Sendable (String) -> [RedactionMatch]
  ) {
    self.category = category
    self.matcher = matcher
  }

  public func matches(in text: String) -> [RedactionMatch] {
    matcher(text)
  }
}

public extension RedactionRule {
  static func regex(
    category: RedactionCategory,
    pattern: String,
    options: NSRegularExpression.Options = [.caseInsensitive],
    confidence: Double,
    captureGroupToRedact: Int? = nil,
    validator: (@Sendable (String) -> Bool)? = nil
  ) -> RedactionRule {
    guard let expression = try? NSRegularExpression(pattern: pattern, options: options) else {
      return RedactionRule(category: category) { _ in [] }
    }

    return RedactionRule(category: category) { text in
      let searchRange = NSRange(text.startIndex..<text.endIndex, in: text)
      return expression.matches(in: text, options: [], range: searchRange).compactMap { match in
        let matchRange: NSRange
        if let captureGroupToRedact {
          guard captureGroupToRedact < match.numberOfRanges else {
            return nil
          }
          matchRange = match.range(at: captureGroupToRedact)
        } else {
          matchRange = match.range
        }

        guard matchRange.location != NSNotFound, matchRange.length > 0 else {
          return nil
        }

        guard let range = Range(matchRange, in: text) else {
          return nil
        }

        let candidate = String(text[range])
        if let validator, !validator(candidate) {
          return nil
        }

        return RedactionMatch(
          category: category,
          range: matchRange,
          confidence: confidence
        )
      }
    }
  }
}
