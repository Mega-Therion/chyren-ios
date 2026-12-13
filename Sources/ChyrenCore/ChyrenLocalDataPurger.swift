import Foundation

/// Shared clear-all implementation so the local-data deletion path is portable and testable.
/// Store objects still clear their published in-memory arrays before this file/cache sweep.
public enum ChyrenLocalDataPurger {
    public static let protectedStoreKeys = [
        "chyren.local-memory.v1",
        "chyren.local.conversations.v1",
        "chyren.local.active-conversation.v1",
        "chyren.local.outbox.v1",
        "chyren.local.safety.v1",
        "chyren.gateway.url"
    ]

    @discardableResult
    public static func purge(
        fileStore: ProtectedLocalStore = .shared,
        temporaryDirectory: URL = FileManager.default.temporaryDirectory,
        fileManager: FileManager = .default,
        clearCaches: () -> Void
    ) throws -> [URL] {
        for key in protectedStoreKeys {
            fileStore.removeData(forKey: key)
        }
        clearCaches()
        return try ChyrenTemporaryFilePurger.removeOwnedFiles(in: temporaryDirectory, fileManager: fileManager)
    }
}
