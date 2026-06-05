import ApplicationServices
import AppKit

@MainActor
enum AccessibilityPermissionController {
  static var isTrusted: Bool {
    AXIsProcessTrusted()
  }

  @discardableResult
  static func requestPrompt() -> Bool {
    let options = [
      kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true
    ] as CFDictionary
    return AXIsProcessTrustedWithOptions(options)
  }

  static func openSettings() {
    let urls = [
      "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility",
      "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility"
    ]

    for value in urls {
      guard let url = URL(string: value), NSWorkspace.shared.open(url) else {
        continue
      }

      return
    }
  }
}
