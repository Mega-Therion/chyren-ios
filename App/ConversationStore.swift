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

/// Device-local transcript cache in NSFileProtectionComplete files. The paired
/// gateway maintains a separate server-side conversation ledger.
@MainActor
final class ConversationStore: ObservableObject {
    @Published private(set) var conversations: [LocalConversation] = []
    private let key = "chyren.local.conversations.v1"
    private let activeKey = "chyren.local.active-conversation.v1"
    private let fileStore: ProtectedLocalStore

    var activeConversationID: String? {
        if let saved = fileStore.loadString(forKey: activeKey),
           conversations.contains(where: { $0.id == saved }) { return saved }
        return conversations.first?.id
    }

    func ensureActiveConversationID() -> String {
        activeConversationID ?? createConversation()
    }

    init(fileStore: ProtectedLocalStore = .shared) {
        self.fileStore = fileStore
        if let data = fileStore.loadData(forKey: key),
           let decoded = try? JSONDecoder().decode([LocalConversation].self, from: data) {
            conversations = decoded.sorted { $0.updatedAt > $1.updatedAt }
        }
    }

    @discardableResult
    func createConversation() -> String {
        let item = LocalConversation()
        conversations.insert(item, at: 0)
        try? fileStore.saveString(item.id, forKey: activeKey)
        _ = persist()
        return item.id
    }

    func select(_ id: String) {
        guard conversations.contains(where: { $0.id == id }) else { return }
        try? fileStore.saveString(id, forKey: activeKey)
    }

    @discardableResult
    func append(role: String, text: String, to id: String) -> Bool {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        let previous = conversations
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
        guard persist() else {
            conversations = previous
            return false
        }
        return true
    }

    func delete(_ id: String) {
        conversations.removeAll { $0.id == id }
        if fileStore.loadString(forKey: activeKey) == id {
            if let next = conversations.first?.id {
                try? fileStore.saveString(next, forKey: activeKey)
            } else {
                fileStore.removeData(forKey: activeKey)
            }
        }
        _ = persist()
    }

    @discardableResult
    func deleteAll() -> Bool {
        conversations.removeAll()
        let activeRemoved = fileStore.removeData(forKey: activeKey)
        let conversationsRemoved = fileStore.removeData(forKey: key)
        return activeRemoved && conversationsRemoved
    }

    func exportURL(
        memoryEntries: [LocalMemoryEntry] = [],
        pendingOutbox: [OutboxMessage] = [],
        safetyReports: [LocalSafetyReport] = [],
        blockedConversationIDs: [String] = []
    ) throws -> URL {
        let payload = ChyrenExportPayload(
            exportedAt: .now,
            conversations: conversations,
            memoryEntries: memoryEntries,
            pendingOutbox: pendingOutbox,
            safetyReports: safetyReports,
            locallyBlockedConversationIDs: blockedConversationIDs.sorted()
        )
        let data = try JSONEncoder.pretty.encode(payload)
        return try fileStore.writeTemporaryFile(data, fileName: "chyren-data-export.json")
    }

    func exportTextURL(
        memoryEntries: [LocalMemoryEntry] = [],
        pendingOutbox: [OutboxMessage] = [],
        safetyReports: [LocalSafetyReport] = []
    ) throws -> URL {
        var lines = [
            "CHYREN PERSONAL DATA EXPORT",
            "Exported: \(ISO8601DateFormatter().string(from: .now))",
            "",
            "CONVERSATIONS"
        ]
        for conversation in conversations {
            lines.append("")
            lines.append("# \(conversation.title)")
            for message in conversation.messages {
                lines.append("[\(message.createdAt.formatted(date: .numeric, time: .shortened))] \(message.role.uppercased()): \(message.text)")
            }
        }
        lines.append("")
        lines.append("SAVED MEMORY")
        for entry in memoryEntries {
            lines.append("")
            lines.append("# \(entry.title)")
            lines.append(entry.content)
        }
        lines.append("")
        lines.append("PENDING OFFLINE MESSAGES")
        for item in pendingOutbox {
            lines.append("[\(item.createdAt.formatted(date: .numeric, time: .shortened))] \(item.text)")
        }
        lines.append("")
        lines.append("PENDING LOCAL REPORTS (NOT SUBMITTED TO THE GATEWAY)")
        for report in safetyReports {
            lines.append("[\(report.createdAt.formatted(date: .numeric, time: .shortened))] \(report.category): \(report.messageSnapshot)")
            if !report.details.isEmpty { lines.append("Details: \(report.details)") }
        }
        return try fileStore.writeTemporaryFile(Data(lines.joined(separator: "\n").utf8), fileName: "chyren-data-export.txt")
    }

    private func persist() -> Bool {
        guard !conversations.isEmpty else {
            return fileStore.removeData(forKey: key)
        }
        guard let data = try? JSONEncoder().encode(conversations) else { return false }
        do {
            try fileStore.saveData(data, forKey: key)
            return true
        } catch {
            return false
        }
    }
}

private struct ChyrenExportPayload: Codable {
    let exportedAt: Date
    let conversations: [LocalConversation]
    let memoryEntries: [LocalMemoryEntry]
    let pendingOutbox: [OutboxMessage]
    let safetyReports: [LocalSafetyReport]
    let locallyBlockedConversationIDs: [String]
}

private extension JSONEncoder {
    static var pretty: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }
}
