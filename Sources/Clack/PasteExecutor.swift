import AppKit

@MainActor
enum PasteExecutor {
  enum Result: Equatable {
    case posted
    case missingAccessibilityPermission
    case failedToCreateEvent
  }

  static func pasteAfterMenuCloses(onResult: @escaping @MainActor (Result) -> Void = { _ in }) {
    Task { @MainActor in
      try? await Task.sleep(nanoseconds: 140_000_000)
      onResult(paste())
    }
  }

  private static func paste() -> Result {
    guard AccessibilityPermissionController.isTrusted else {
      AccessibilityPermissionController.requestPrompt()
      return .missingAccessibilityPermission
    }

    guard
      let keyDown = CGEvent(keyboardEventSource: nil, virtualKey: 9, keyDown: true),
      let keyUp = CGEvent(keyboardEventSource: nil, virtualKey: 9, keyDown: false)
    else {
      return .failedToCreateEvent
    }

    keyDown.flags = .maskCommand
    keyUp.flags = .maskCommand
    keyDown.post(tap: .cghidEventTap)
    keyUp.post(tap: .cghidEventTap)
    return .posted
  }
}
