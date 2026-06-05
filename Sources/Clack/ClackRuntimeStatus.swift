import Combine
import Foundation

@MainActor
final class ClackRuntimeStatus: ObservableObject {
  @Published var automaticPasteWarning: String?
  @Published var hotKeyRegistrationWarning: String?
  @Published var redactionMigrationMessage: String?
}
