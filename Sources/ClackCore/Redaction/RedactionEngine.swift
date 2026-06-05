import Foundation

public struct RedactionEngine: Sendable {
  private let rules: [RedactionRule]

  public init(rules: [RedactionRule] = .defaults) {
    self.rules = rules
  }

  public func redact(
    _ text: String,
    enabledCategories: Set<RedactionCategory>
  ) -> RedactionResult {
    guard !text.isEmpty else {
      return RedactionResult(original: text, redacted: text, matches: [])
    }

    var matches: [RedactionMatch] = []
    for rule in rules where enabledCategories.contains(rule.category) {
      matches.append(contentsOf: rule.matches(in: text))
    }

    matches = Self.removeOverlaps(matches)
    let redacted = Self.apply(matches: matches, to: text)
    return RedactionResult(original: text, redacted: redacted, matches: matches)
  }

  static func removeOverlaps(_ matches: [RedactionMatch]) -> [RedactionMatch] {
    let rankedMatches = matches.sorted(by: isPreferred)
    var selected: [RedactionMatch] = []

    for match in rankedMatches where !selected.contains(where: { overlaps(match, $0) }) {
      selected.append(match)
    }

    return selected.sorted {
      if $0.rangeLocation == $1.rangeLocation {
        return $0.rangeLength < $1.rangeLength
      }
      return $0.rangeLocation < $1.rangeLocation
    }
  }

  static func apply(matches: [RedactionMatch], to text: String) -> String {
    let replacements = matches.compactMap { match -> (Range<String.Index>, String)? in
      guard let range = Range(match.nsRange, in: text) else {
        return nil
      }
      return (range, match.replacement)
    }.sorted { $0.0.lowerBound < $1.0.lowerBound }

    guard !replacements.isEmpty else {
      return text
    }

    var result = ""
    var cursor = text.startIndex
    for (range, replacement) in replacements {
      result += text[cursor..<range.lowerBound]
      result += replacement
      cursor = range.upperBound
    }
    result += text[cursor..<text.endIndex]
    return result
  }

  private static func overlaps(_ lhs: RedactionMatch, _ rhs: RedactionMatch) -> Bool {
    let lhsRange = lhs.rangeLocation..<(lhs.rangeLocation + lhs.rangeLength)
    let rhsRange = rhs.rangeLocation..<(rhs.rangeLocation + rhs.rangeLength)
    return lhsRange.overlaps(rhsRange)
  }

  private static func isPreferred(_ lhs: RedactionMatch, _ rhs: RedactionMatch) -> Bool {
    if lhs.confidence != rhs.confidence {
      return lhs.confidence > rhs.confidence
    }

    if lhs.rangeLength != rhs.rangeLength {
      return lhs.rangeLength > rhs.rangeLength
    }

    if lhs.category.severityRank != rhs.category.severityRank {
      return lhs.category.severityRank > rhs.category.severityRank
    }

    return lhs.rangeLocation < rhs.rangeLocation
  }
}

public extension Array where Element == RedactionRule {
  static let defaults: [RedactionRule] = [
    .regex(
      category: .sshPrivateKey,
      pattern: #"-----BEGIN OPENSSH PRIVATE KEY-----[\s\S]*?-----END OPENSSH PRIVATE KEY-----"#,
      confidence: 1
    ),
    .regex(
      category: .privateKey,
      pattern: #"-----BEGIN (?:[A-Z ]+ )?PRIVATE KEY-----[\s\S]*?-----END (?:[A-Z ]+ )?PRIVATE KEY-----"#,
      confidence: 0.99
    ),
    .regex(
      category: .databaseURL,
      pattern: #"\b(?:DATABASE_URL|POSTGRES_URL|POSTGRESQL_URL|MYSQL_URL|REDIS_URL|MONGODB_URI)\s*[:=]\s*['"]?([^\s'"]+)['"]?"#,
      confidence: 0.98,
      captureGroupToRedact: 1
    ),
    .regex(
      category: .apiKey,
      pattern: #"\b(?:OPENAI_API_KEY|ANTHROPIC_API_KEY|GITHUB_TOKEN|GITHUB_API_KEY|API_KEY|VERCEL_OIDC_TOKEN|ACCESS_TOKEN|accessToken|client_secret)\s*[:=]\s*['"]?([^\s'"]+)['"]?"#,
      confidence: 0.94,
      captureGroupToRedact: 1
    ),
    .regex(
      category: .password,
      pattern: #"\b(?:[A-Za-z0-9_.-]*password|passwd|pwd|db_password)\b\s*[:=]\s*['"]?([^\s'"]+)['"]?"#,
      confidence: 0.92,
      captureGroupToRedact: 1
    ),
    .regex(
      category: .bearerToken,
      pattern: #"\bBearer\s+([A-Za-z0-9._~+/\-=]{12,})"#,
      confidence: 0.95,
      captureGroupToRedact: 1
    ),
    .regex(
      category: .environmentSecret,
      pattern: #"\b[A-Z0-9_]*(?:TOKEN|SECRET|PASSWORD|PASSWD|API_KEY|OIDC_TOKEN)[A-Z0-9_]*\s*[:=]\s*['"]?([^\s'"]+)['"]?"#,
      confidence: 0.86,
      captureGroupToRedact: 1
    ),
    .regex(
      category: .apiKey,
      pattern: #"\b(?:AKIA|ASIA)[0-9A-Z]{16}\b"#,
      options: [],
      confidence: 0.98
    ),
    .regex(
      category: .apiKey,
      pattern: #"\b(?:sk-proj-|sk-svcacct-|sk-ant-|AIza|npm_|glpat-)[A-Za-z0-9_-]{20,}\b|\bsk-[A-Za-z0-9_-]{32,}\b"#,
      options: [],
      confidence: 0.97
    ),
    .regex(
      category: .apiKey,
      pattern: #"\bghp_[A-Za-z0-9_]{20,}\b|\bgithub_pat_[A-Za-z0-9_]{20,}\b|\bxox[baprs]-[A-Za-z0-9-]{10,}\b|\bsk_(?:live|test)_[A-Za-z0-9_]{10,}\b"#,
      confidence: 0.96
    ),
    .regex(
      category: .jwt,
      pattern: #"\b[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\b"#,
      options: [],
      confidence: 0.93,
      validator: { JWTValidator.isValid($0) }
    ),
    .regex(
      category: .creditCard,
      pattern: #"(?<!\d)(?:\d[ -]?){13,19}(?!\d)"#,
      options: [],
      confidence: 0.9,
      validator: { LuhnValidator.isValid($0) }
    ),
    .regex(
      category: .email,
      pattern: #"\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b"#,
      confidence: 0.84
    ),
    .regex(
      category: .phoneNumber,
      pattern: #"(?<!\w)(?:\+?\d{1,3}[\s.-]*)?(?:\(\d{3}\)|\d{3})[\s.-]*\d{3}[\s.-]*\d{4}(?!\w)"#,
      options: [],
      confidence: 0.78,
      validator: { PhoneValidator.isValid($0) }
    ),
    .regex(
      category: .ipAddress,
      pattern: #"(?<![\w.])(?:\d{1,3}\.){3}\d{1,3}(?![\w.])"#,
      options: [],
      confidence: 0.88,
      validator: { IPAddressValidator.isValidIPv4($0) }
    ),
    .regex(
      category: .ipAddress,
      pattern: #"(?<![\w:])(?:[A-Fa-f0-9]{0,4}:){2,7}[A-Fa-f0-9]{0,4}(?![\w:])"#,
      options: [],
      confidence: 0.82,
      validator: { IPAddressValidator.isValidIPv6($0) }
    ),
    .regex(
      category: .macAddress,
      pattern: #"\b[0-9A-F]{2}(?::[0-9A-F]{2}){5}\b"#,
      confidence: 0.9
    ),
    .regex(
      category: .urlWithCredentials,
      pattern: #"\b[a-z][a-z0-9+.-]*://[^:@/\s]+(?::[^@/\s]*)?@[^\s'"]+"#,
      confidence: 0.9
    ),
    RedactionRule(category: .sensitiveFilePath) { text in
      SensitiveFilePathDetector.matches(in: text)
    }
  ]
}

private enum JWTValidator {
  static func isValid(_ candidate: String) -> Bool {
    let segments = candidate.split(separator: ".", omittingEmptySubsequences: false)
    guard segments.count == 3 else {
      return false
    }

    guard segments.allSatisfy({ !$0.isEmpty && $0.range(of: #"^[A-Za-z0-9_-]+$"#, options: .regularExpression) != nil }) else {
      return false
    }

    return decodedJSONObject(segments[0]) != nil
      && decodedJSONObject(segments[1]) != nil
      && segments[2].count >= 8
  }

  private static func decodedJSONObject(_ segment: Substring) -> [String: Any]? {
    guard let data = base64URLDecode(String(segment)) else {
      return nil
    }

    return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
  }

  private static func base64URLDecode(_ value: String) -> Data? {
    var base64 = value
      .replacingOccurrences(of: "-", with: "+")
      .replacingOccurrences(of: "_", with: "/")
    let padding = (4 - base64.count % 4) % 4
    base64 += String(repeating: "=", count: padding)
    return Data(base64Encoded: base64)
  }
}

private enum PhoneValidator {
  static func isValid(_ candidate: String) -> Bool {
    let digits = candidate.compactMap(\.wholeNumberValue)
    let hasPhonePunctuation = candidate.contains("+")
      || candidate.contains("(")
      || candidate.contains(")")
      || candidate.contains("-")
      || candidate.contains(".")
    return hasPhonePunctuation && digits.count >= 10 && digits.count <= 15
  }
}
