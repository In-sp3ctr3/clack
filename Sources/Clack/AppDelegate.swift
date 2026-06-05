import AppKit
import ClackCore
import Combine
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
  private let preferences: ClackPreferences
  private let store: ClipboardHistoryStore
  private let runtimeStatus = ClackRuntimeStatus()

  private var monitor: PasteboardMonitor?
  private var globalHotKeys: GlobalHotKeyController?
  private var statusItem: NSStatusItem?
  private var panel: ClackFloatingPanel?
  private let previewPopover = ClackPreviewPopoverController()
  private var suppressPanelOpenUntil: Date?
  private var preferencesWindowController: NSWindowController?
  private var cancellables: Set<AnyCancellable> = []

  override init() {
    let preferences = ClackPreferences()
    self.preferences = preferences
    self.store = ClipboardHistoryStore(
      maxStoredItems: preferences.historyLimit,
      persistence: JSONHistoryPersistence()
    )

    super.init()
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    configureStatusItem()
    configureGlobalHotKeys()
    observePreferences()
    runRedactionMigrationIfNeeded()

    let monitor = PasteboardMonitor(
      store: store,
      preferences: preferences
    )
    monitor.start()
    self.monitor = monitor
  }

  func applicationWillTerminate(_ notification: Notification) {
    if preferences.clearHistoryOnQuit {
      store.clearAll()
    }

    if preferences.clearSystemClipboardOnQuit {
      NSPasteboard.general.clearContents()
    }
  }

  private func configureStatusItem() {
    let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

    if let button = statusItem.button {
      button.target = self
      button.action = #selector(togglePopover(_:))
      button.sendAction(on: [.leftMouseUp, .rightMouseUp])
      button.toolTip = "Clack clipboard history"
      button.setAccessibilityLabel("Clack clipboard history")
      button.setAccessibilityHelp("Opens the Clack clipboard history popover.")
    }

    self.statusItem = statusItem
    updateStatusItem()
  }

  private func observePreferences() {
    preferences.objectWillChange
      .sink { [weak self] _ in
        Task { @MainActor in
          self?.updateStatusItem()
        }
      }
      .store(in: &cancellables)

    preferences.$openShortcut
      .sink { [weak self] shortcut in
        self?.globalHotKeys?.update(shortcut: shortcut)
      }
      .store(in: &cancellables)

    store.$items
      .sink { [weak self] _ in
        self?.updateStatusItem()
      }
      .store(in: &cancellables)
  }

  private func runRedactionMigrationIfNeeded() {
    do {
      guard
        let summary = try RedactionHistoryMigrationCoordinator(
          preferences: preferences,
          store: store
        ).runIfNeeded()
      else {
        return
      }

      if summary.changedCount > 0 {
        runtimeStatus.redactionMigrationMessage = migrationMessage(for: summary)
      }
    } catch {
      runtimeStatus.redactionMigrationMessage =
        "Redaction migration could not finish. Existing history was left unchanged."
    }
  }

  private func migrationMessage(for summary: RedactionHistoryScanSummary) -> String {
    "Scanned \(summary.scannedCount) items. Redacted \(summary.redactedCount). Skipped \(summary.skippedCount)."
  }

  private func updateStatusItem() {
    guard let button = statusItem?.button else {
      return
    }

    if preferences.showMenuIcon {
      button.image = menuBarImage()
    } else {
      button.image = nil
    }

    let recentCopy = preferences.showRecentCopyInMenuBar
      ? ClipboardDisplayPolicy.safeMenuBarPreview(for: store.items.first)
      : nil

    if let recentCopy, !recentCopy.isEmpty {
      button.title = preferences.showMenuIcon ? " \(recentCopy)" : "Clack \(recentCopy)"
    } else {
      button.title = preferences.showMenuIcon ? "" : "Clack"
    }
  }

  private func menuBarImage() -> NSImage? {
    let image = Bundle.main.url(
      forResource: "ClackMenuBarTemplate",
      withExtension: "png"
    ).flatMap(NSImage.init(contentsOf:)) ?? NSImage(
      systemSymbolName: "doc.on.clipboard",
      accessibilityDescription: "Clack"
    )

    image?.isTemplate = true
    image?.size = NSSize(width: 18, height: 18)
    image?.accessibilityDescription = "Clack"
    return image
  }

  private func makeClipboardActions() -> ClipboardActions {
    let actions = ClipboardActions(
      restore: { [weak self] item, options in
        self?.restore(item, options: options)
      },
      togglePin: { [weak self] item in
        self?.store.togglePin(item.id)
      },
      delete: { [weak self] item in
        self?.store.delete(item.id)
      },
      clearUnpinned: { [weak self] in
        self?.store.clearUnpinned()
      },
      showPreferences: { [weak self] in
        self?.closePanel()
        self?.showPreferences()
      },
      showAbout: { [weak self] in
        self?.closePanel()
        self?.showAbout()
      },
      quit: {
        NSApplication.shared.terminate(nil)
      }
    )

    return actions
  }

  private func configureGlobalHotKeys() {
    let globalHotKeys = GlobalHotKeyController(
      shortcut: preferences.openShortcut,
      onRegistrationFailed: { [weak self] shortcut, status in
        self?.runtimeStatus.hotKeyRegistrationWarning =
          "Could not register \(shortcut.display). Another app may already use it. Choose a different Open shortcut in Preferences. Status: \(status)."
      },
      onRegistrationSucceeded: { [weak self] _ in
        self?.runtimeStatus.hotKeyRegistrationWarning = nil
      }
    ) { [weak self] in
      self?.togglePopover(nil)
    }
    globalHotKeys.start()
    self.globalHotKeys = globalHotKeys
  }

  private func restore(_ item: ClipboardItem, options: ClipboardRestoreOptions) {
    if
      options.redactionMode == .requestOriginal,
      item.sensitivity.isSensitive,
      !confirmOriginalRestore(pasteAfterRestore: options.pasteAfterRestore)
    {
      return
    }

    let resolver = ClipboardRestoreResolver(
      enabledCategories: preferences.enabledRedactionCategories
    )
    let request = ClipboardRestoreRequest(
      plainTextOnly: options.plainTextOnly,
      redactionMode: options.redactionMode
    )
    let payload: ClipboardRestorePayload
    do {
      payload = try resolver.payload(for: item, request: request)
    } catch {
      showRestoreError(error)
      return
    }

    let pasteboard = NSPasteboard.general
    pasteboard.clearContents()
    var didWrite = false

    switch payload.kind {
    case .text:
      didWrite = pasteboard.setString(payload.content, forType: .string)
    case .richText:
      didWrite = pasteboard.setString(payload.content, forType: .string)

      if !options.plainTextOnly {
        for representation in payload.richTextRepresentations {
          didWrite = pasteboard.setData(
            representation.data,
            forType: NSPasteboard.PasteboardType(representation.type)
          ) || didWrite
        }
      }
    case .file:
      let urls = payload.fileURLs.map { URL(fileURLWithPath: $0) as NSURL }
      if !urls.isEmpty {
        didWrite = pasteboard.writeObjects(urls)
      }
    case .image:
      if
        let imageData = payload.imageData,
        let image = NSImage(data: imageData)
      {
        didWrite = pasteboard.writeObjects([image])
      } else if let imageData = payload.imageData {
        didWrite = pasteboard.setData(
          imageData,
          forType: NSPasteboard.PasteboardType(payload.imageContentType ?? "public.png")
        )
      }
    }

    if didWrite {
      monitor?.ignoreChange(count: pasteboard.changeCount)
      store.markRestored(item.id)
    }

    closePanel()

    if didWrite, options.pasteAfterRestore {
      PasteExecutor.pasteAfterMenuCloses { [weak self] result in
        self?.handlePasteExecutionResult(result)
      }
    }
  }

  private func showRestoreError(_ error: Error) {
    let alert = NSAlert()
    alert.messageText = "This clipboard item cannot be restored that way"
    if let restoreError = error as? ClipboardRestoreError {
      switch restoreError {
      case .originalRestoreUnavailableInV1:
        alert.informativeText = "Original restore is only available for sensitive clips kept under the explicit Keep original policy."
      case .redactedRestoreUnavailableForItemKind:
        alert.informativeText = "Redacted restore is available for text items only. Images are not OCR-redacted in this version."
      }
    } else {
      alert.informativeText = "Clack could not resolve a safe restore payload."
    }
    alert.addButton(withTitle: "OK")
    alert.runModal()
  }

  private func handlePasteExecutionResult(_ result: PasteExecutor.Result) {
    switch result {
    case .posted:
      runtimeStatus.automaticPasteWarning = nil
    case .missingAccessibilityPermission:
      runtimeStatus.automaticPasteWarning =
        "Automatic paste requires Accessibility permission. Enable Clack in System Settings -> Privacy & Security -> Accessibility."
      showAccessibilityPermissionAlert()
    case .failedToCreateEvent:
      runtimeStatus.automaticPasteWarning =
        "Clack restored the item to your clipboard, but could not paste automatically. Press Command-V manually."
    }
  }

  private func confirmOriginalRestore(pasteAfterRestore: Bool) -> Bool {
    let alert = NSAlert()
    alert.messageText = pasteAfterRestore ? "Paste original sensitive content?" : "Copy original sensitive content?"
    alert.informativeText =
      "This will place the unredacted clipboard item on the system clipboard. Use the redacted action unless you specifically need the original."
    alert.alertStyle = .warning
    alert.addButton(withTitle: pasteAfterRestore ? "Paste Original" : "Copy Original")
    alert.addButton(withTitle: "Cancel")
    return alert.runModal() == .alertFirstButtonReturn
  }

  private func showAccessibilityPermissionAlert() {
    let alert = NSAlert()
    alert.messageText = "Automatic paste requires Accessibility permission"
    alert.informativeText =
      "Clack restored the item to your clipboard, but macOS needs Accessibility permission before Clack can paste automatically."
    alert.addButton(withTitle: "Open Settings")
    alert.addButton(withTitle: "Not Now")

    if alert.runModal() == .alertFirstButtonReturn {
      AccessibilityPermissionController.openSettings()
    }
  }

  private func showPreferences() {
    if let preferencesWindowController {
      preferencesWindowController.showWindow(nil)
      preferencesWindowController.window?.makeKeyAndOrderFront(nil)
      NSApplication.shared.activate(ignoringOtherApps: true)
      return
    }

    let view = PreferencesView(
      preferences: preferences,
      store: store,
      runtimeStatus: runtimeStatus
    )

    let window = NSWindow(
      contentRect: NSRect(origin: .zero, size: PreferencesView.preferredWindowSize),
      styleMask: [.titled, .closable, .miniaturizable, .resizable],
      backing: .buffered,
      defer: false
    )
    window.title = "General"
    window.contentMinSize = PreferencesView.preferredWindowSize
    window.center()
    window.contentViewController = NSHostingController(rootView: view)

    let controller = NSWindowController(window: window)
    preferencesWindowController = controller
    controller.showWindow(nil)
    NSApplication.shared.activate(ignoringOtherApps: true)
  }

  private func showAbout() {
    NSApplication.shared.activate(ignoringOtherApps: true)
    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
    NSApplication.shared.orderFrontStandardAboutPanel(options: [
      .applicationName: "Clack",
      .applicationVersion: version,
      .version: build.isEmpty ? version : build,
      .credits: NSAttributedString(string: "A native macOS clipboard memory tool.")
    ])
  }

  @objc private func togglePopover(_ sender: AnyObject?) {
    guard let button = statusItem?.button else {
      return
    }

    if panel?.isPresented == true {
      closePanel()
    } else {
      if shouldSuppressPanelOpen() {
        return
      }

      openPanel(relativeTo: button)
    }
  }

  private func openPanel(relativeTo button: NSStatusBarButton) {
    let panel = ClackFloatingPanel(
      contentSize: ClackPopoverView.compactContentSize,
      popupLocation: preferences.popupLocation,
      statusButton: button,
      onClose: { [weak self] in
        self?.suppressPanelOpenUntil = Date().addingTimeInterval(0.25)
        self?.previewPopover.close()
        self?.panel = nil
      },
      rootView: ClackPopoverView(
        store: store,
        preferences: preferences,
        actions: makeClipboardActions(),
        showPreview: { [weak self] item, rowRect in
          self?.showPreview(item, anchoredTo: rowRect)
        },
        hidePreview: { [weak self] in
          self?.previewPopover.close()
        }
      )
    )

    self.panel = panel
    panel.open()
  }

  private func closePanel() {
    previewPopover.close()
    panel?.close()
    panel = nil
  }

  private func showPreview(_ item: ClipboardItem, anchoredTo rowRect: NSRect) {
    guard
      let panel,
      let contentView = panel.contentView
    else {
      return
    }

    previewPopover.show(
      item: item,
      relativeTo: rowRect,
      of: contentView,
      pinShortcutDisplay: preferences.pinShortcut.display,
      deleteShortcutDisplay: preferences.deleteShortcut.display
    )
  }

  private func shouldSuppressPanelOpen() -> Bool {
    guard let suppressPanelOpenUntil else {
      return false
    }

    if Date() < suppressPanelOpenUntil {
      return true
    }

    self.suppressPanelOpenUntil = nil
    return false
  }
}
