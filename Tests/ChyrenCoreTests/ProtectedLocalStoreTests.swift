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

    func testRepeatedMemoryOptOutRemainsPurgeInstruction() {
        for enabled in [true, false, false, true, false] {
            XCTAssertEqual(LocalMemoryConsentPolicy.mustPurgeExistingEntries(newValue: enabled), !enabled)
        }
    }
}
