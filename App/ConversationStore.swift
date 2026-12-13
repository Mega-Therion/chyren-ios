import Foundation
import Combine

struct ConversationMessage: Codable, Identifiable, Equatable {
    let id: UUID
    let role: String
    let text: String
    let createdAt: Date

    init(role: String, text: String, createdAt: Date = .now) {
        self.id = UUID()
        self.role = role
        self.text = text
        self.createdAt = createdAt
    }
}

struct LocalConversation: Codable, Identifiable, Equatable {
    let id: String
    var title: String
    var messages: [ConversationMessage]
    var updatedAt: Date

    init(id: String = UUID().uuidString, title: String = "New conversation", messages: [ConversationMessage] = [], updatedAt: Date = .now) {
        self.id = id
        self.title = title
        self.messages = messages
        self.updatedAt = updatedAt
    }
}

/// Device-local transcript cache. The gateway keeps its own authenticated ledger copy.
@MainActor
final class ConversationStore: ObservableObject {
    @Published private(set) var conversations: [LocalConversation] = []
    private let key = "chyren.local.conversations.v1"
    private let activeKey = "chyren.local.active-conversation.v1"

    var activeConversationID: String? {
        if let saved = UserDefaults.standard.string(forKey: activeKey),
           conversations.contains(where: { $0.id == saved }) { return saved }
        return conversations.first?.id
    }

    func ensureActiveConversationID() -> String {
        activeConversationID ?? createConversation()
    }

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode([LocalConversation].self, from: data) {
            conversations = decoded.sorted { $0.updatedAt > $1.updatedAt }
        }
    }

    @discardableResult
    func createConversation() -> String {
        let item = LocalConversation()
        conversations.insert(item, at: 0)
        UserDefaults.standard.set(item.id, forKey: activeKey)
        persist()
        return item.id
    }

    func select(_ id: String) {
        guard conversations.contains(where: { $0.id == id }) else { return }
        UserDefaults.standard.set(id, forKey: activeKey)
    }

    func append(role: String, text: String, to id: String) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        if let index = conversations.firstIndex(where: { $0.id == id }) {
            conversations[index].messages.append(ConversationMessage(role: role, text: text))
            conversations[index].updatedAt = .now
            if conversations[index].title == "New conversation", role == "user" {
                conversations[index].title = String(text.prefix(56))
            }
        } else {
            var item = LocalConversation(id: id)
            item.messages.append(ConversationMessage(role: role, text: text))
            item.title = role == "user" ? String(text.prefix(56)) : "New conversation"
            conversations.insert(item, at: 0)
        }
        conversations.sort { $0.updatedAt > $1.updatedAt }
        persist()
    }

    func delete(_ id: String) {
        conversations.removeAll { $0.id == id }
        if let current = UserDefaults.standard.string(forKey: activeKey), current == id {
            if let next = conversations.first?.id {
                UserDefaults.standard.set(next, forKey: activeKey)
            } else {
                UserDefaults.standard.removeObject(forKey: activeKey)
            }
        }
        persist()
    }

    func deleteAll() {
        conversations.removeAll()
        UserDefaults.standard.removeObject(forKey: activeKey)
        UserDefaults.standard.removeObject(forKey: key)
    }

    func exportURL(memoryEntries: [LocalMemoryEntry] = [], pendingOutbox: [OutboxMessage] = []) throws -> URL {
        let payload = ChyrenExportPayload(exportedAt: .now, conversations: conversations, memoryEntries: memoryEntries, pendingOutbox: pendingOutbox)
        let data = try JSONEncoder.pretty.encode(payload)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("chyren-data-export.json")
        try data.write(to: url, options: .atomic)
        return url
    }

    private func persist() {
        guard !conversations.isEmpty else {
            UserDefaults.standard.removeObject(forKey: key)
            return
        }
        guard let data = try? JSONEncoder().encode(conversations) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}

private struct ChyrenExportPayload: Codable {
    let exportedAt: Date
    let conversations: [LocalConversation]
    let memoryEntries: [LocalMemoryEntry]
    let pendingOutbox: [OutboxMessage]
}

private extension JSONEncoder {
    static var pretty: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }
}
