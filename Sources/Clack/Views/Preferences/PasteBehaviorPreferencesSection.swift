import ClackCore
import SwiftUI

struct PasteBehaviorPreferencesSection: View {
  @ObservedObject var preferences: ClackPreferences
  @ObservedObject var runtimeStatus: ClackRuntimeStatus

  var body: some View {
    HStack(alignment: .top, spacing: 12) {
      PreferenceLabel("Behavior")

      VStack(alignment: .leading, spacing: 5) {
        Toggle("Paste automatically", isOn: pasteAutomaticallyBinding)
        Toggle("Paste without formatting", isOn: $preferences.pasteWithoutFormatting)

        if let warning = automaticPasteWarning {
          HStack(spacing: 8) {
            Text(warning)

            Button("Open Settings") {
              AccessibilityPermissionController.openSettings()
            }
            .buttonStyle(.link)
          }
          .font(.callout)
          .foregroundStyle(.red)
        }

        VStack(alignment: .leading, spacing: 2) {
          ForEach(behaviorHelpLines, id: \.self) { line in
            Text(line)
          }
        }
        .font(.system(size: 10))
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
      }
      .toggleStyle(.checkbox)
    }
  }

  private var pasteAutomaticallyBinding: Binding<Bool> {
    Binding(
      get: { preferences.pasteAutomatically },
      set: { isEnabled in
        preferences.pasteAutomatically = isEnabled

        if isEnabled, !AccessibilityPermissionController.isTrusted {
          AccessibilityPermissionController.requestPrompt()
          runtimeStatus.automaticPasteWarning =
            "Automatic paste requires Accessibility permission."
        } else if !isEnabled {
          runtimeStatus.automaticPasteWarning = nil
        }
      }
    )
  }

  private var automaticPasteWarning: String? {
    if let warning = runtimeStatus.automaticPasteWarning {
      return warning
    }

    if preferences.pasteAutomatically, !AccessibilityPermissionController.isTrusted {
      return "Automatic paste requires Accessibility permission."
    }

    return nil
  }

  private var behaviorHelpLines: [String] {
    switch (preferences.pasteAutomatically, preferences.pasteWithoutFormatting) {
    case (false, false):
      [
        "Select with ⌘ pressed to copy item.",
        "Select with ⌥ pressed to copy and paste item.",
        "Select with ⇧⌘ pressed to copy, clear formatting, and paste item."
      ]
    case (true, false):
      [
        "Select with ⌥ pressed to copy item.",
        "Select with ⌘ pressed to copy and paste item.",
        "Select with ⇧⌘ pressed to copy, clear formatting, and paste item."
      ]
    case (false, true):
      [
        "Select with ⌘ pressed to copy item.",
        "Select with ⇧⌥ pressed to copy and paste item.",
        "Select with ⌥ pressed to copy, clear formatting, and paste item."
      ]
    case (true, true):
      [
        "Select with ⌥ pressed to copy item.",
        "Select with ⇧⌘ pressed to copy and paste item.",
        "Select with ⌘ pressed to copy, clear formatting, and paste item."
      ]
    }
  }
}
