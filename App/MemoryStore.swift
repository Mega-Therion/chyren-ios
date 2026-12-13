import Foundation
import Combine

public struct LocalMemoryEntry: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public var title: String
    public var content: String
    public let createdAt: Date
    public let sourceConversationID: String?

    public init(id: String = UUID().uuidString, title: String, content: String, createdAt: Date = Date(), sourceConversationID: String? = nil) {
        self.id = id
        self.title = title
        self.content = content
        self.createdAt = createdAt
        self.sourceConversationID = sourceConversationID
    }
}

/// Separate, device-local ledger. Entries are created only after an explicit save.
/// There is no automatic expiry: entries remain until the user deletes them, disables
/// memory (which purges all entries), or clears local app data.
@MainActor
public final class MemoryStore: ObservableObject {
    @Published public private(set) var entries: [LocalMemoryEntry] = []
    private let key = "chyren.local-memory.v1"
    private let fileStore: ProtectedLocalStore

    public init(fileStore: ProtectedLocalStore = .shared) {
        self.fileStore = fileStore
        if let data = fileStore.loadData(forKey: key),
           let decoded = try? JSONDecoder().decode([LocalMemoryEntry].self, from: data) {
            entries = decoded.sorted { $0.createdAt > $1.createdAt }
        }
    }

    @discardableResult
    public func add(title: String, content: String, sourceConversationID: String? = nil) -> LocalMemoryEntry? {
        let cleanContent = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanContent.isEmpty else { return nil }
        let suppliedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let derivedTitle = String(cleanContent.split(whereSeparator: \.isNewline).first ?? Substring(cleanContent)).prefix(72)
        let finalTitle = String((suppliedTitle.isEmpty ? String(derivedTitle) : suppliedTitle).prefix(120))
        let entry = LocalMemoryEntry(title: finalTitle, content: String(cleanContent.prefix(20_000)), sourceConversationID: sourceConversationID)
        entries.insert(entry, at: 0)
        persist()
        return entry
    }

    public func update(id: String, title: String, content: String) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        let cleanContent = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanContent.isEmpty else { return }
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        entries[index].title = String((cleanTitle.isEmpty ? entries[index].title : cleanTitle).prefix(120))
        entries[index].content = String(cleanContent.prefix(20_000))
        persist()
    }

    public func delete(id: String) {
        entries.removeAll { $0.id == id }
        persist()
    }

    public func deleteAll() {
        entries.removeAll()
        fileStore.removeData(forKey: key)
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(entries) else { return }
        try? fileStore.saveData(data, forKey: key)
    }
}
