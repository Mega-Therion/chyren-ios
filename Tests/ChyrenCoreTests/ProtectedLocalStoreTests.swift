import XCTest
@testable import ChyrenCore

final class ProtectedLocalStoreTests: XCTestCase {
    func testMemoryIsOffByDefaultAndOptOutRequiresPurge() {
        XCTAssertFalse(LocalMemoryConsentPolicy.defaultEnabled)
        XCTAssertTrue(LocalMemoryConsentPolicy.mustPurgeExistingEntries(newValue: false))
        XCTAssertFalse(LocalMemoryConsentPolicy.mustPurgeExistingEntries(newValue: true))
    }

    func testLegacyUserDefaultsJSONMigratesToProtectedFileAndIsRemoved() throws {
        let suiteName = "ProtectedLocalStoreTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let legacy = Data("{\"text\":\"private transcript\"}".utf8)
        defaults.set(legacy, forKey: "chyren.local.conversations.v1")
        let store = ProtectedLocalStore(directoryURL: directory, defaults: defaults)

        XCTAssertEqual(store.loadData(forKey: "chyren.local.conversations.v1"), legacy)
        XCTAssertNil(defaults.data(forKey: "chyren.local.conversations.v1"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: directory.path))
    }

    func testLegacyGatewayURLMigratesOutOfUserDefaults() throws {
        let suiteName = "ProtectedLocalStoreTests.URL.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        defaults.set("https://gateway.example.invalid", forKey: "chyren.gateway.url")
        let store = ProtectedLocalStore(directoryURL: directory, defaults: defaults)

        XCTAssertEqual(store.loadString(forKey: "chyren.gateway.url"), "https://gateway.example.invalid")
        XCTAssertNil(defaults.string(forKey: "chyren.gateway.url"))
    }

    func testRemovingEveryLocalStoreKeyDeletesMemoryChatOutboxAndSafetyFiles() throws {
        let suiteName = "ProtectedLocalStoreTests.Delete.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ProtectedLocalStore(directoryURL: directory, defaults: defaults)
        let keys = [
            "chyren.local-memory.v1",
            "chyren.local.conversations.v1",
            "chyren.local.active-conversation.v1",
            "chyren.local.outbox.v1",
            "chyren.local.safety.v1",
            "chyren.gateway.url"
        ]

        for key in keys { try store.saveData(Data("test".utf8), forKey: key) }
        for key in keys { store.removeData(forKey: key) }

        for key in keys { XCTAssertNil(store.loadData(forKey: key), "key should be absent: \(key)") }
        let remaining = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        XCTAssertTrue(remaining.isEmpty)
    }

    func testTemporaryPurgeRemovesInputAudioSpeechVideoAndExportsOnly() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let owned = [
            "chyren-input-123.m4a",
            "chyren-speech-456.mp4",
            "chyren-data-export.json",
            "chyren-data-export.txt"
        ]
        for name in owned {
            try Data("private".utf8).write(to: directory.appendingPathComponent(name))
        }
        let unrelated = directory.appendingPathComponent("other-app-cache.dat")
        try Data("keep".utf8).write(to: unrelated)

        let removed = try ChyrenTemporaryFilePurger.removeOwnedFiles(in: directory)

        XCTAssertEqual(Set(removed.map(\.lastPathComponent)), Set(owned))
        XCTAssertTrue(FileManager.default.fileExists(atPath: unrelated.path))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: directory.path), ["other-app-cache.dat"])
    }

    func testCompleteLocalDataPurgeClearsStoresCacheOutboxAndTemporaryMedia() throws {
        let suiteName = "ProtectedLocalStoreTests.FullPurge.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let stores = root.appendingPathComponent("PrivateData", isDirectory: true)
        let temps = root.appendingPathComponent("tmp", isDirectory: true)
        try FileManager.default.createDirectory(at: temps, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let store = ProtectedLocalStore(directoryURL: stores, defaults: defaults)
        for key in ChyrenLocalDataPurger.protectedStoreKeys {
            try store.saveData(Data("sensitive".utf8), forKey: key)
        }
        // Legacy values must be removed as well as any migrated protected files.
        defaults.set(Data("legacy transcript".utf8), forKey: "chyren.local.conversations.v1")
        defaults.set("https://legacy.invalid", forKey: "chyren.gateway.url")

        let media = [
            "chyren-input-1.m4a",
            "chyren-speech-2.mp4",
            "chyren-data-export.json"
        ]
        for name in media { try Data("private".utf8).write(to: temps.appendingPathComponent(name)) }
        let unrelated = temps.appendingPathComponent("do-not-delete.bin")
        try Data("keep".utf8).write(to: unrelated)
        var cacheWasCleared = false

        let removed = try ChyrenLocalDataPurger.purge(
            fileStore: store,
            temporaryDirectory: temps,
            fileManager: .default,
            clearCaches: { cacheWasCleared = true }
        )

        XCTAssertTrue(cacheWasCleared)
        XCTAssertEqual(Set(removed.map(\.lastPathComponent)), Set(media))
        for key in ChyrenLocalDataPurger.protectedStoreKeys {
            XCTAssertNil(store.loadData(forKey: key), "protected key remains: \(key)")
            XCTAssertNil(defaults.data(forKey: key), "legacy data remains: \(key)")
            XCTAssertNil(defaults.string(forKey: key), "legacy string remains: \(key)")
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: unrelated.path))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: temps.path), ["do-not-delete.bin"])
    }

    func testOptOutPurgesExistingMemoryFileAndReEnableDoesNotRestoreIt() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ProtectedLocalStore(directoryURL: directory)

        try store.saveData(Data("[{\\"content\\":\\"explicitly saved note\\"}]".utf8), forKey: "chyren.local-memory.v1")
        XCTAssertTrue(LocalMemoryConsentPolicy.apply(newValue: false) {
            store.removeData(forKey: "chyren.local-memory.v1")
        })
        XCTAssertNil(store.loadData(forKey: "chyren.local-memory.v1"))

        XCTAssertTrue(LocalMemoryConsentPolicy.apply(newValue: true) {
            XCTFail("Re-enabling memory must not restore or create prior entries")
            return false
        })
        XCTAssertNil(store.loadData(forKey: "chyren.local-memory.v1"))

        // Turning it off again purges on every opt-out, including if another
        // explicit save occurred after the user re-enabled memory.
        try store.saveData(Data("[{\\"content\\":\\"new note\\"}]".utf8), forKey: "chyren.local-memory.v1")
        XCTAssertTrue(LocalMemoryConsentPolicy.apply(newValue: false) {
            store.removeData(forKey: "chyren.local-memory.v1")
        })
        XCTAssertNil(store.loadData(forKey: "chyren.local-memory.v1"))
    }

    func testPurgeFailsClosedWhenProtectedStoreFilesCannotBeRemoved() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let protected = root.appendingPathComponent("PrivateData", isDirectory: true)
        try FileManager.default.createDirectory(at: protected, withIntermediateDirectories: true)
        let fileStore = ProtectedLocalStore(directoryURL: protected)
        for key in ChyrenLocalDataPurger.protectedStoreKeys {
            try fileStore.saveData(Data("private".utf8), forKey: key)
        }

        let blocker = protected.appendingPathComponent("cannot-remove")
        try Data("blocking".utf8).write(to: blocker)
        let noDeleteManager = FileManager()
        // Put a regular file at a store key's parent path so the key is present
        // in UserDefaults fallback but inaccessible through the file hierarchy.
        let blockedRoot = root.appendingPathComponent("blocked")
        try Data("not-a-directory".utf8).write(to: blockedRoot)
        let blockedStore = ProtectedLocalStore(directoryURL: blockedRoot)
        var cacheCleared = false

        XCTAssertThrowsError(try ChyrenLocalDataPurger.purge(
            fileStore: blockedStore,
            temporaryDirectory: root,
            fileManager: noDeleteManager,
            clearCaches: { cacheCleared = true }
        ))
        XCTAssertFalse(cacheCleared, "Caches must not be marked cleared when a protected store purge fails.")
    }

    func testRepeatedMemoryOptOutRemainsPurgeInstruction() {
        for enabled in [true, false, false, true, false] {
            XCTAssertEqual(LocalMemoryConsentPolicy.mustPurgeExistingEntries(newValue: enabled), !enabled)
        }
    }
}
