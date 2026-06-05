import Darwin
import Foundation

public enum LuhnValidator {
  public static func isValid(_ raw: String) -> Bool {
    let digits = raw.compactMap(\.wholeNumberValue)
    guard digits.count >= 13, digits.count <= 19 else { return false }

    var sum = 0
    var shouldDouble = false
    for digit in digits.reversed() {
      var value = digit
      if shouldDouble {
        value *= 2
        if value > 9 { value -= 9 }
      }
      sum += value
      shouldDouble.toggle()
    }
    return sum % 10 == 0
  }
}

public enum IPAddressValidator {
  public static func isValidIPv4(_ candidate: String) -> Bool {
    let parts = candidate.split(separator: ".", omittingEmptySubsequences: false)
    guard parts.count == 4 else { return false }

    return parts.allSatisfy { part in
      guard !part.isEmpty else { return false }
      guard let value = Int(part), value >= 0, value <= 255 else { return false }
      if part.count > 1, part.first == "0" { return false }
      return true
    }
  }

  public static func isValidIPv6(_ candidate: String) -> Bool {
    guard candidate.contains(":") else {
      return false
    }

    var address = in6_addr()
    return candidate.withCString { inet_pton(AF_INET6, $0, &address) == 1 }
  }
}

public enum SensitiveFilePathDetector {
  public static func isSensitive(_ path: String) -> Bool {
    let normalizedPath = normalized(path)
    let name = URL(fileURLWithPath: normalizedPath).lastPathComponent.lowercased()

    if name == ".env" || name.hasPrefix(".env.") {
      return true
    }

    let exactNames: Set<String> = [
      ".npmrc",
      ".netrc",
      ".pypirc",
      ".pgpass",
      "id_rsa",
      "id_dsa",
      "id_ecdsa",
      "id_ed25519",
      "private_key.pem",
      "credentials.json",
      "firebase-adminsdk.json",
      "secrets.json",
      "secrets.yml",
      "secrets.yaml",
      "service-account.json",
      "service_account.json"
    ]

    if exactNames.contains(name) {
      return true
    }

    let sensitiveSuffixes = [
      ".pem",
      ".key",
      ".p12",
      ".pfx",
      ".jks",
      ".p8",
      ".kdbx"
    ]

    if sensitiveSuffixes.contains(where: { name.hasSuffix($0) }) {
      return true
    }

    let sensitiveComponents: Set<String> = [
      "secrets",
      "credentials",
      "private",
      "ssh",
      ".ssh",
      ".aws",
      ".kube",
      ".gnupg"
    ]
    return normalizedPath
      .split(separator: "/")
      .dropLast()
      .contains { sensitiveComponents.contains($0.lowercased()) }
  }

  public static func matches(in text: String) -> [RedactionMatch] {
    var matches: [RedactionMatch] = []
    var tokenStart = text.startIndex

    while tokenStart < text.endIndex {
      while tokenStart < text.endIndex, text[tokenStart].isWhitespace {
        tokenStart = text.index(after: tokenStart)
      }

      guard tokenStart < text.endIndex else {
        break
      }

      var tokenEnd = tokenStart
      while tokenEnd < text.endIndex, !text[tokenEnd].isWhitespace {
        tokenEnd = text.index(after: tokenEnd)
      }

      let tokenRange = tokenStart..<tokenEnd
      if let sensitiveRange = sensitiveRange(in: text, tokenRange: tokenRange) {
        matches.append(
          RedactionMatch(
            category: .sensitiveFilePath,
            range: NSRange(sensitiveRange, in: text),
            confidence: 0.94
          )
        )
      }

      tokenStart = tokenEnd
    }

    return matches
  }

  private static func sensitiveRange(
    in text: String,
    tokenRange: Range<String.Index>
  ) -> Range<String.Index>? {
    var lowerBound = tokenRange.lowerBound
    var upperBound = tokenRange.upperBound

    while lowerBound < upperBound, character(text[lowerBound], isIn: leadingTrimCharacters) {
      lowerBound = text.index(after: lowerBound)
    }

    while upperBound > lowerBound {
      let previous = text.index(before: upperBound)
      guard character(text[previous], isIn: trailingTrimCharacters) else {
        break
      }
      upperBound = previous
    }

    guard lowerBound < upperBound else {
      return nil
    }

    let candidate = String(text[lowerBound..<upperBound])
    return isSensitive(candidate) ? lowerBound..<upperBound : nil
  }

  private static func normalized(_ path: String) -> String {
    let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)

    if
      trimmed.lowercased().hasPrefix("file://"),
      let url = URL(string: trimmed),
      url.isFileURL
    {
      return url.path
    }

    return trimmed.removingPercentEncoding ?? trimmed
  }

  private static let leadingTrimCharacters = CharacterSet(charactersIn: #""'([{<"#)
  private static let trailingTrimCharacters = CharacterSet(charactersIn: #""')]}>,;"#)

  private static func character(_ character: Character, isIn characterSet: CharacterSet) -> Bool {
    String(character).rangeOfCharacter(from: characterSet) != nil
  }
}
