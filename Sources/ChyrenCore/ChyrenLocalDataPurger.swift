import Foundation

public enum ChyrenLocalDataPurgeError: Error, Equatable {
    case couldNotRemoveProtectedStores([String])
}

/// Shared clear-all implementation so the local-data deletion path is portable and testable.
/// Store objects clear their published in-memory arrays before this file/cache sweep.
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
        let failedKeys = protectedStoreKeys.filter { !fileStore.removeData(forKey: $0) }
        guard failedKeys.isEmpty else {
            throw ChyrenLocalDataPurgeError.couldNotRemoveProtectedStores(failedKeys)
        }
        let removedTemporaryFiles = try ChyrenTemporaryFilePurger.removeOwnedFiles(
            in: temporaryDirectory,
            fileManager: fileManager
        )
        clearCaches()
        return removedTemporaryFiles
    }
}
