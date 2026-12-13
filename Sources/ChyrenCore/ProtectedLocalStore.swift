import Foundation

/// File-backed local data store. On iOS each file and its directory receive
/// NSFileProtectionComplete; Apple Data Protection supplies the at-rest encryption
/// and device-unlock key handling. Secrets such as the paired token stay in Keychain.
public final class ProtectedLocalStore {
    public static let shared = ProtectedLocalStore()

    private let fileManager: FileManager
    private let defaults: UserDefaults
    public let directoryURL: URL

    public init(
        directoryURL: URL? = nil,
        defaults: UserDefaults = .standard,
        fileManager: FileManager = .default
    ) {
        self.defaults = defaults
        self.fileManager = fileManager
        let supportRoot = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        self.directoryURL = directoryURL ?? supportRoot.appendingPathComponent("Chyren/PrivateData", isDirectory: true)
    }

    public func loadData(forKey key: String) -> Data? {
        let url = fileURL(forKey: key)
        if fileManager.fileExists(atPath: url.path) {
            return try? Data(contentsOf: url, options: .mappedIfSafe)
        }

        // One-way migration from the legacy UserDefaults JSON cache. Remove the
        // old value only after the protected file has been written successfully.
        guard let legacy = defaults.data(forKey: key) else { return nil }
        do {
            try saveData(legacy, forKey: key)
            defaults.removeObject(forKey: key)
            return legacy
        } catch {
            return nil
        }
    }

    public func saveData(_ data: Data, forKey key: String) throws {
        try prepareDirectory()
        let url = fileURL(forKey: key)
        try atomicWrite(data, to: url)
        try applyProtection(to: url)
    }

    public func loadString(forKey key: String) -> String? {
        let url = fileURL(forKey: key)
        if fileManager.fileExists(atPath: url.path) {
            guard let data = try? Data(contentsOf: url), let value = String(data: data, encoding: .utf8) else { return nil }
            return value
        }
        guard let legacy = defaults.string(forKey: key) else { return nil }
        do {
            try saveString(legacy, forKey: key)
            defaults.removeObject(forKey: key)
            return legacy
        } catch {
            return nil
        }
    }

    public func saveString(_ value: String, forKey key: String) throws {
        try saveData(Data(value.utf8), forKey: key)
    }

    @discardableResult
    public func removeData(forKey key: String) -> Bool {
        let url = fileURL(forKey: key)
        do {
            try fileManager.removeItem(at: url)
        } catch let cocoa as CocoaError where cocoa.code == .fileNoSuchFile {
            // Already absent is a successful idempotent deletion.
        } catch {
            return false
        }
        guard !fileManager.fileExists(atPath: url.path) else { return false }
        defaults.removeObject(forKey: key)
        return defaults.object(forKey: key) == nil
    }

    public func removeAll() {
        try? fileManager.removeItem(at: directoryURL)
    }

    /// Creates an empty, protected file for APIs such as AVAudioRecorder that write
    /// directly to a destination URL.
    public func makeProtectedTemporaryFileURL(fileName: String) throws -> URL {
        let url = fileManager.temporaryDirectory.appendingPathComponent(fileName)
        try atomicWrite(Data(), to: url)
        try applyProtection(to: url)
        return url
    }

    public func writeTemporaryFile(_ data: Data, fileName: String) throws -> URL {
        let url = try makeProtectedTemporaryFileURL(fileName: fileName)
        try atomicWrite(data, to: url)
        try applyProtection(to: url)
        return url
    }

    private func fileURL(forKey key: String) -> URL {
        let safeName = key.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? String($0) : "-" }.joined()
        return directoryURL.appendingPathComponent(safeName).appendingPathExtension("json")
    }

    private func prepareDirectory() throws {
        try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        try applyProtection(to: directoryURL)
    }

    private func atomicWrite(_ data: Data, to url: URL) throws {
        var options: Data.WritingOptions = [.atomic]
        #if os(iOS)
        options.insert(.completeFileProtection)
        #endif
        try data.write(to: url, options: options)
    }

    private func applyProtection(to url: URL) throws {
        #if os(iOS)
        try fileManager.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: url.path)
        var resourceValues = URLResourceValues()
        resourceValues.isExcludedFromBackup = true
        var protectedURL = url
        try protectedURL.setResourceValues(resourceValues)
        #endif
    }
}

/// Deletion policy for explicit saved memory. Turning memory off always purges all
/// existing notes; the next enablement must be a fresh, deliberate user action.
public enum LocalMemoryConsentPolicy {
    public static let defaultEnabled = false

    public static func mustPurgeExistingEntries(newValue: Bool) -> Bool {
        !newValue
    }

    /// Runs the required purge on every off transition. Enabling memory never
    /// creates entries or migrates old content back into the ledger.
    public static func apply(newValue: Bool, deleteExisting: () -> Bool) -> Bool {
        guard mustPurgeExistingEntries(newValue: newValue) else { return true }
        return deleteExisting()
    }
}

/// Removes only app-owned transient files. Other applications' temporary files are
/// never touched. Used by clear-local-data and by tests to verify MP4/M4A/export cleanup.
public enum ChyrenTemporaryFilePurger {
    public static let ownedPrefixes = ["chyren-input-", "chyren-speech-", "chyren-data-export"]

    @discardableResult
    public static func removeOwnedFiles(in directory: URL, fileManager: FileManager = .default) throws -> [URL] {
        guard fileManager.fileExists(atPath: directory.path) else { return [] }
        let files = try fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        let owned = files.filter { url in ownedPrefixes.contains { url.lastPathComponent.hasPrefix($0) } }
        for url in owned { try fileManager.removeItem(at: url) }
        return owned
    }
}
