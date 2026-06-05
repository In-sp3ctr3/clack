import Foundation

public enum RedactionCategory: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
  case apiKey
  case bearerToken
  case jwt
  case password
  case privateKey
  case creditCard
  case email
  case phoneNumber
  case ipAddress
  case macAddress
  case urlWithCredentials
  case sshPrivateKey
  case environmentSecret
  case databaseURL
  case sensitiveFilePath
  case personalName
  case address

  public var id: String { rawValue }

  public static let defaultEnabledRedactionCategories: Set<RedactionCategory> = [
    .apiKey,
    .bearerToken,
    .jwt,
    .password,
    .privateKey,
    .sshPrivateKey,
    .creditCard,
    .email,
    .phoneNumber,
    .ipAddress,
    .macAddress,
    .urlWithCredentials,
    .environmentSecret,
    .databaseURL,
    .sensitiveFilePath
  ]

  public var displayName: String {
    switch self {
    case .apiKey: "API keys"
    case .bearerToken: "Bearer tokens"
    case .jwt: "JWTs"
    case .password: "Passwords"
    case .privateKey: "Private keys"
    case .creditCard: "Credit cards"
    case .email: "Email addresses"
    case .phoneNumber: "Phone numbers"
    case .ipAddress: "IP addresses"
    case .macAddress: "MAC addresses"
    case .urlWithCredentials: "URLs with credentials"
    case .sshPrivateKey: "SSH private keys"
    case .environmentSecret: "Environment secrets"
    case .databaseURL: "Database URLs"
    case .sensitiveFilePath: "Sensitive file paths"
    case .personalName: "Names"
    case .address: "Addresses"
    }
  }

  public var replacementLabel: String {
    switch self {
    case .apiKey: "API_KEY"
    case .bearerToken: "BEARER_TOKEN"
    case .jwt: "JWT"
    case .password: "PASSWORD"
    case .privateKey: "PRIVATE_KEY"
    case .creditCard: "CREDIT_CARD"
    case .email: "EMAIL"
    case .phoneNumber: "PHONE"
    case .ipAddress: "IP_ADDRESS"
    case .macAddress: "MAC_ADDRESS"
    case .urlWithCredentials: "URL_CREDENTIALS"
    case .sshPrivateKey: "SSH_PRIVATE_KEY"
    case .environmentSecret: "ENV_SECRET"
    case .databaseURL: "DATABASE_URL"
    case .sensitiveFilePath: "SENSITIVE_FILE_PATH"
    case .personalName: "NAME"
    case .address: "ADDRESS"
    }
  }

  var severityRank: Int {
    switch self {
    case .privateKey, .sshPrivateKey: 100
    case .databaseURL, .sensitiveFilePath: 90
    case .environmentSecret: 80
    case .password: 75
    case .apiKey, .bearerToken, .jwt: 70
    case .urlWithCredentials: 65
    case .creditCard: 60
    case .email, .phoneNumber, .ipAddress, .macAddress: 40
    case .personalName, .address: 20
    }
  }
}
