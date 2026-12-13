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

    func enqueueReport(conversationID: String, messageID: String, message: String, category: String, details: String) {
        let report = LocalSafetyReport(
            conversationID: conversationID,
            messageID: messageID,
            messageSnapshot: String(message.prefix(20_000)),
            category: category,
            details: String(details.trimmingCharacters(in: .whitespacesAndNewlines).prefix(2_000))
        )
        pendingReports.insert(report, at: 0)
        persist()
    }

    func removeReport(id: String) {
        pendingReports.removeAll { $0.id == id }
        persist()
    }

    func blockConversation(_ id: String) {
        blockedConversationIDs.insert(id)
        persist()
    }

    func unblockConversation(_ id: String) {
        blockedConversationIDs.remove(id)
        persist()
    }

    func clear() {
        pendingReports.removeAll()
        blockedConversationIDs.removeAll()
        fileStore.removeData(forKey: key)
    }

    private func persist() {
        let state = LocalSafetyState(reports: pendingReports, blockedConversationIDs: blockedConversationIDs)
        guard let data = try? JSONEncoder().encode(state) else { return }
        try? fileStore.saveData(data, forKey: key)
    }
}
