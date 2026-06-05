import Combine
import Foundation

public struct RedactionHistoryScanSummary: Equatable, Sendable {
  public var scannedCount: Int
  public var changedCount: Int
  public var skippedCount: Int
  public var backupURL: URL?

  public init(
    scannedCount: Int,
    changedCount: Int,
    skippedCount: Int,
    backupURL: URL? = nil
  ) {
    self.scannedCount = scannedCount
    self.changedCount = changedCount
    self.skippedCount = skippedCount
    self.backupURL = backupURL
  }

  public var redactedCount: Int {
    max(0, changedCount - skippedCount)
  }
}

public enum ClipboardHistoryStoreError: Error, Equatable, Sendable {
  case saveFailed(String)
}

@MainActor
public final class ClipboardHistoryStore: ObservableObject {
  nonisolated public static let defaultLimit = 200
  nonisolated public static let minimumLimit = 1
  nonisolated public static let maximumLimit = 5_000

  @Published public private(set) var items: [ClipboardItem]
  @Published public var searchText = ""
  @Published public private(set) var lastPersistenceError: String?

  public private(set) var maxStoredItems: Int

  private let persistence: ClipboardHistoryPersisting?

  public init(
    maxStoredItems: Int = ClipboardHistoryStore.defaultLimit,
    persistence: ClipboardHistoryPersisting? = nil,
    loadSavedItems: Bool = true
  ) {
    self.maxStoredItems = Self.clampedLimit(maxStoredItems)
    self.persistence = persistence

    if loadSavedItems, let persistence {
      do {
        let loadedItems = try persistence.load()
        let normalizedItems = loadedItems.map(Self.normalizedLoadedItem)
        self.items = normalizedItems
        if normalizedItems != loadedItems {
          try persistence.save(normalizedItems)
        }
      } catch {
        self.items = []
        self.lastPersistenceError = error.localizedDescription
      }
    } else {
      self.items = []
    }

    sortItems()
    trimToLimit()
  }

  public var filteredItems: [ClipboardItem] {
    items.filter { $0.matches(searchText) }
  }

  nonisolated public static func clampedLimit(_ value: Int) -> Int {
    min(max(value, minimumLimit), maximumLimit)
  }

  @discardableResult
  public func recordCopy(
    _ content: String,
    sourceApp: String? = nil,
    sourceBundleIdentifier: String? = nil,
    sourceProcessIdentifier: Int? = nil,
    sourceConfidence: ClipboardSourceConfidence = .unknown,
    sourceCapturedAt: Date? = nil,
    pasteboardTypes: [String] = [],
    at date: Date = Date()
  ) -> ClipboardItem? {
    recordItem(
      kind: .text,
      content: content,
      sourceApp: sourceApp,
      sourceBundleIdentifier: sourceBundleIdentifier,
      sourceProcessIdentifier: sourceProcessIdentifier,
      sourceConfidence: sourceConfidence,
      sourceCapturedAt: sourceCapturedAt,
      pasteboardTypes: pasteboardTypes,
      at: date
    )
  }

  @discardableResult
  public func recordItem(
    kind: ClipboardItemKind,
    content: String,
    sourceApp: String? = nil,
    sourceBundleIdentifier: String? = nil,
    sourceProcessIdentifier: Int? = nil,
    sourceConfidence: ClipboardSourceConfidence = .unknown,
    sourceCapturedAt: Date? = nil,
    pasteboardTypes: [String] = [],
    fileURLs: [String] = [],
    richTextRepresentations: [ClipboardDataRepresentation] = [],
    redactedContent: String? = nil,
    imageData: Data? = nil,
    imageContentType: String? = nil,
    imagePixelWidth: Int? = nil,
    imagePixelHeight: Int? = nil,
    sensitivity: ClipboardSensitivity = .none,
    at date: Date = Date()
  ) -> ClipboardItem? {
    let incomingItem = ClipboardItem(
      kind: kind,
      content: content,
      sourceApp: normalizedSource(sourceApp),
      sourceBundleIdentifier: normalizedSource(sourceBundleIdentifier),
      sourceProcessIdentifier: sourceProcessIdentifier,
      sourceConfidence: sourceConfidence,
      sourceCapturedAt: sourceCapturedAt,
      firstCopiedAt: date,
      lastCopiedAt: date,
      pasteboardTypes: pasteboardTypes,
      fileURLs: fileURLs,
      richTextRepresentations: richTextRepresentations,
      redactedContent: redactedContent,
      imageData: imageData,
      imageContentType: imageContentType,
      imagePixelWidth: imagePixelWidth,
      imagePixelHeight: imagePixelHeight,
      sensitivity: sensitivity
    )

    return recordItem(incomingItem)
  }

  @discardableResult
  public func recordItem(_ incomingItem: ClipboardItem) -> ClipboardItem? {
    let incomingItem = Self.normalizedLoadedItem(incomingItem)

    guard incomingItem.hasStorablePayload else {
      return nil
    }

    if let existingIndex = items.firstIndex(where: { $0.representsSameClipboardPayload(as: incomingItem) }) {
      var existingItem = items.remove(at: existingIndex)
      existingItem.copyCount += 1
      existingItem.lastCopiedAt = incomingItem.lastCopiedAt
      existingItem.content = incomingItem.content
      existingItem.redactedContent = incomingItem.redactedContent
      existingItem.pasteboardTypes = incomingItem.pasteboardTypes
      existingItem.sourceConfidence = incomingItem.sourceConfidence
      existingItem.sourceCapturedAt = incomingItem.sourceCapturedAt
      existingItem.sensitivity = incomingItem.sensitivity

      if let sourceApp = incomingItem.sourceApp {
        existingItem.sourceApp = sourceApp
      }

      if let sourceBundleIdentifier = incomingItem.sourceBundleIdentifier {
        existingItem.sourceBundleIdentifier = sourceBundleIdentifier
      }

      if let sourceProcessIdentifier = incomingItem.sourceProcessIdentifier {
        existingItem.sourceProcessIdentifier = sourceProcessIdentifier
      }

      if !incomingItem.fileURLs.isEmpty {
        existingItem.fileURLs = incomingItem.fileURLs
      }

      if !incomingItem.richTextRepresentations.isEmpty {
        existingItem.richTextRepresentations = incomingItem.richTextRepresentations
      }

      if incomingItem.kind == .file {
        existingItem.imageData = nil
        existingItem.imageContentType = nil
        existingItem.imagePixelWidth = nil
        existingItem.imagePixelHeight = nil
      } else if incomingItem.imageData != nil {
        existingItem.imageData = incomingItem.imageData
        existingItem.imageContentType = incomingItem.imageContentType
        existingItem.imagePixelWidth = incomingItem.imagePixelWidth
        existingItem.imagePixelHeight = incomingItem.imagePixelHeight
      }

      items.append(existingItem)
      sortItems()
      trimToLimit()
      save()
      return existingItem
    }

    items.append(incomingItem)
    sortItems()
    trimToLimit()
    save()
    return incomingItem
  }

  public func updateLimit(_ limit: Int) {
    maxStoredItems = Self.clampedLimit(limit)
    trimToLimit()
    save()
  }

  public func togglePin(_ itemID: ClipboardItem.ID) {
    guard let index = items.firstIndex(where: { $0.id == itemID }) else {
      return
    }

    items[index].isPinned.toggle()
    sortItems()
    trimToLimit()
    save()
  }

  public func markRestored(_ itemID: ClipboardItem.ID, at date: Date = Date()) {
    guard let index = items.firstIndex(where: { $0.id == itemID }) else {
      return
    }

    var item = items.remove(at: index)
    item.copyCount += 1
    item.lastCopiedAt = date
    items.append(item)
    sortItems()
    trimToLimit()
    save()
  }

  public func delete(_ itemID: ClipboardItem.ID) {
    items.removeAll { $0.id == itemID }
    save()
  }

  public func clearUnpinned() {
    items.removeAll { !$0.isPinned }
    save()
  }

  public func clearAll() {
    items.removeAll()
    save()
  }

  @discardableResult
  public func redactSensitiveHistory(
    processor: SensitiveClipboardProcessor,
    at date: Date = Date()
  ) -> Int {
    (try? scanAndRedactSensitiveHistory(processor: processor, at: date).changedCount) ?? 0
  }

  @discardableResult
  public func scanAndRedactSensitiveHistory(
    processor: SensitiveClipboardProcessor,
    at date: Date = Date(),
    backupFileName: String? = nil
  ) throws -> RedactionHistoryScanSummary {
    var processedItems: [ClipboardItem] = []
    var changedCount = 0
    var skippedCount = 0

    for item in items {
      let payload = SensitiveClipboardPayload(
        kind: item.kind,
        content: item.content,
        fileURLs: item.fileURLs,
        richTextRepresentations: item.richTextRepresentations,
        redactedContent: item.redactedContent,
        sensitivity: item.sensitivity
      )

      switch processor.process(payload: payload, observedAt: date) {
      case let .store(processed):
        var updatedItem = item
        updatedItem.kind = processed.kind
        updatedItem.content = processed.content
        updatedItem.fileURLs = processed.fileURLs
        updatedItem.richTextRepresentations = processed.richTextRepresentations
        updatedItem.redactedContent = processed.redactedContent
        updatedItem.sensitivity = processed.sensitivity

        if updatedItem.kind == .file {
          updatedItem.imageData = nil
          updatedItem.imageContentType = nil
          updatedItem.imagePixelWidth = nil
          updatedItem.imagePixelHeight = nil
        }

        if updatedItem != item {
          changedCount += 1
        }

        processedItems.append(updatedItem)
      case .skip:
        changedCount += 1
        skippedCount += 1
      }
    }

    guard changedCount > 0 else {
      return RedactionHistoryScanSummary(
        scannedCount: items.count,
        changedCount: 0,
        skippedCount: 0
      )
    }

    let backupURL = try backupHistoryIfNeeded(fileName: backupFileName)
    let originalItems = items
    items = processedItems
    sortItems()
    trimToLimit()
    let finalItems = items

    if let persistence {
      do {
        try persistence.save(finalItems)
        lastPersistenceError = nil
      } catch {
        items = originalItems
        lastPersistenceError = error.localizedDescription
        throw ClipboardHistoryStoreError.saveFailed(error.localizedDescription)
      }
    }

    return RedactionHistoryScanSummary(
      scannedCount: processedItems.count + skippedCount,
      changedCount: changedCount,
      skippedCount: skippedCount,
      backupURL: backupURL
    )
  }

  public func item(withID itemID: ClipboardItem.ID) -> ClipboardItem? {
    items.first { $0.id == itemID }
  }

  private func sortItems() {
    items.sort { lhs, rhs in
      if lhs.isPinned != rhs.isPinned {
        return lhs.isPinned
      }

      return lhs.lastCopiedAt > rhs.lastCopiedAt
    }
  }

  private func trimToLimit() {
    let pinnedItems = items.filter(\.isPinned)
    let unpinnedLimit = max(0, maxStoredItems - pinnedItems.count)
    let unpinnedItems = Array(items.filter { !$0.isPinned }.prefix(unpinnedLimit))

    items = pinnedItems + unpinnedItems
    sortItems()
  }

  private func save() {
    guard let persistence else {
      return
    }

    do {
      try persistence.save(items)
      lastPersistenceError = nil
    } catch {
      lastPersistenceError = error.localizedDescription
    }
  }

  private func backupHistoryIfNeeded(fileName: String?) throws -> URL? {
    guard let fileName else {
      return nil
    }

    guard let backupPersistence = persistence as? ClipboardHistoryBackupCreating else {
      return nil
    }

    return try backupPersistence.createBackup(fileName: fileName)
  }

  private func normalizedSource(_ sourceApp: String?) -> String? {
    let trimmedSource = sourceApp?.trimmingCharacters(in: .whitespacesAndNewlines)

    guard let trimmedSource, !trimmedSource.isEmpty else {
      return nil
    }

    return trimmedSource
  }

  private static func normalizedLoadedItem(_ item: ClipboardItem) -> ClipboardItem {
    guard item.kind == .file else {
      return item
    }

    var normalized = item
    normalized.imageData = nil
    normalized.imageContentType = nil
    normalized.imagePixelWidth = nil
    normalized.imagePixelHeight = nil
    return normalized
  }
}
