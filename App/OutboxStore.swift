import Foundation
import Combine

public struct OutboxMessage: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let text: String
    public let conversationID: String
    public let gatewayBaseURL: String?
    public let createdAt: Date

    public init(id: String = UUID().uuidString, text: String, conversationID: String, gatewayBaseURL: String?, createdAt: Date = Date()) {
        self.id = id
        self.text = text
        self.conversationID = conversationID
        self.gatewayBaseURL = gatewayBaseURL
        self.createdAt = createdAt
    }
}

/// Typed messages queued locally while the paired gateway is unreachable.
/// The queue is stored in a Data Protection file, not UserDefaults.
@MainActor
public final class OutboxStore: ObservableObject {
    @Published public private(set) var pending: [OutboxMessage] = []
    private let key = "chyren.local.outbox.v1"
    private let fileStore: ProtectedLocalStore

    public init(fileStore: ProtectedLocalStore = .shared) {
        self.fileStore = fileStore
        if let data = fileStore.loadData(forKey: key),
           let decoded = try? JSONDecoder().decode([OutboxMessage].self, from: data) {
            pending = decoded.sorted { $0.createdAt < $1.createdAt }
        }
    }

    @discardableResult
    public func enqueue(text: String, conversationID: String, gatewayBaseURL: String) -> OutboxMessage? {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return nil }
        let item = OutboxMessage(text: String(clean.prefix(20_000)), conversationID: conversationID, gatewayBaseURL: gatewayBaseURL)
        pending.append(item)
        persist()
        return item
    }

    public func remove(id: String) {
        pending.removeAll { $0.id == id }
        persist()
    }

    @discardableResult
    public func removeAll(for conversationID: String) -> Bool {
        let previous = pending
        pending.removeAll { $0.conversationID == conversationID }
        guard persist() else {
            pending = previous
            return false
        }
        return true
    }

    @discardableResult
    public func clear() -> Bool {
        pending.removeAll()
        return fileStore.removeData(forKey: key)
    }

    private func persist() {
        guard !pending.isEmpty else {
            fileStore.removeData(forKey: key)
            return
        }
        guard let data = try? JSONEncoder().encode(pending) else { return }
        try? fileStore.saveData(data, forKey: key)
    }
}
