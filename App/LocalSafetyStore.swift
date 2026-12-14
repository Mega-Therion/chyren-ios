import Foundation
import Combine

struct LocalSafetyReport: Codable, Equatable, Identifiable {
    let id: String
    let conversationID: String
    let messageID: String
    let messageSnapshot: String
    let category: String
    let details: String
    let createdAt: Date

    init(
        id: String = UUID().uuidString,
        conversationID: String,
        messageID: String,
        messageSnapshot: String,
        category: String,
        details: String,
        createdAt: Date = .now
    ) {
        self.id = id
        self.conversationID = conversationID
        self.messageID = messageID
        self.messageSnapshot = messageSnapshot
        self.category = category
        self.details = details
        self.createdAt = createdAt
    }
}

private struct LocalSafetyState: Codable {
    var reports: [LocalSafetyReport] = []
    var blockedConversationIDs: Set<String> = []
}

/// Report drafts and conversation mutes are protected device-local controls.
/// They are not evidence of a report delivered to the service or a server-side block.
@MainActor
final class LocalSafetyStore: ObservableObject {
    @Published private(set) var pendingReports: [LocalSafetyReport] = []
    @Published private(set) var blockedConversationIDs: Set<String> = []

    private let key = "chyren.local.safety.v1"
    private let fileStore: ProtectedLocalStore

    init(fileStore: ProtectedLocalStore = .shared) {
        self.fileStore = fileStore
        if let data = fileStore.loadData(forKey: key),
           let state = try? JSONDecoder().decode(LocalSafetyState.self, from: data) {
            pendingReports = state.reports.sorted { $0.createdAt > $1.createdAt }
            blockedConversationIDs = state.blockedConversationIDs
        }
    }

    var pendingReportCount: Int { pendingReports.count }

    func isConversationBlocked(_ id: String) -> Bool {
        blockedConversationIDs.contains(id)
    }

    @discardableResult
    func enqueueReport(conversationID: String, messageID: String, message: String, category: String, details: String) -> Bool {
        let report = LocalSafetyReport(
            conversationID: conversationID,
            messageID: messageID,
            messageSnapshot: String(message.prefix(20_000)),
            category: category,
            details: String(details.trimmingCharacters(in: .whitespacesAndNewlines).prefix(2_000))
        )
        let previous = pendingReports
        pendingReports.insert(report, at: 0)
        guard persist() else {
            pendingReports = previous
            return false
        }
        return true
    }

    @discardableResult
    func removeReport(id: String) -> Bool {
        let previous = pendingReports
        pendingReports.removeAll { $0.id == id }
        guard persist() else {
            pendingReports = previous
            return false
        }
        return true
    }

    @discardableResult
    func blockConversation(_ id: String) -> Bool {
        let previous = blockedConversationIDs
        blockedConversationIDs.insert(id)
        guard persist() else {
            blockedConversationIDs = previous
            return false
        }
        return true
    }

    @discardableResult
    func unblockConversation(_ id: String) -> Bool {
        let previous = blockedConversationIDs
        blockedConversationIDs.remove(id)
        guard persist() else {
            blockedConversationIDs = previous
            return false
        }
        return true
    }

    @discardableResult
    func clear() -> Bool {
        pendingReports.removeAll()
        blockedConversationIDs.removeAll()
        return fileStore.removeData(forKey: key)
    }

    private func persist() -> Bool {
        let state = LocalSafetyState(reports: pendingReports, blockedConversationIDs: blockedConversationIDs)
        guard let data = try? JSONEncoder().encode(state) else { return false }
        do {
            try fileStore.saveData(data, forKey: key)
            return true
        } catch {
            return false
        }
    }
}
