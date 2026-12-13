import Foundation

/// The phone's Keychain, behind a small interface so the fallback can be tested without one.
public protocol KeychainBackend: Sendable {
    /// The stored value (nil when there is none) and the Keychain status code.
    func read(account: String) -> (value: String?, status: Int32)
    /// The Keychain status code (0 is success).
    func write(_ value: String, account: String) -> Int32
    func delete(account: String)
}

/// A copy of each secret in a file inside the app's own container (Application Support).
/// A sideloaded app is re-signed on each install, which can hide the Keychain from the new copy;
/// the app's container survives an update over the same bundle id, so this copy is still there.
public struct SecretFiles: Sendable {
    public let directory: URL
    public init(directory: URL) { self.directory = directory }

    func url(_ account: String) -> URL {
        let safe = account.map { $0.isLetter || $0.isNumber || $0 == "." || $0 == "-" || $0 == "_" ? $0 : "_" }
        return directory.appendingPathComponent(String(safe) + ".secret")
    }

    public func read(account: String) -> String? {
        guard let d = try? Data(contentsOf: url(account)), let s = String(data: d, encoding: .utf8), !s.isEmpty else { return nil }
        return s
    }

    public func write(_ value: String, account: String) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var dir = directory
        var u = url(account)
        #if os(iOS)
        try Data(value.utf8).write(to: u, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
        try Data(value.utf8).write(to: u, options: [.atomic])
        #endif
        #if canImport(Darwin)
        var rv = URLResourceValues()
        rv.isExcludedFromBackup = true
        try? u.setResourceValues(rv)
        try? dir.setResourceValues(rv)
        #endif
        _ = dir; _ = u
    }

    public func delete(account: String) { try? FileManager.default.removeItem(at: url(account)) }
}

/// What is kept in each place: the secret plus when it was saved, so that when the Keychain copy and the
/// file copy disagree (a re-signed install can leave an old copy in the Keychain that it can't replace),
/// the newer one wins. Older copies are the bare secret, with no date.
enum SecretEnvelope {
    static let marker = "TKSECRET1 "

    static func wrap(_ value: String, savedAt: Date) -> String {
        marker + String(Int(savedAt.timeIntervalSince1970)) + "\n" + value
    }

    /// (secret, savedAt). An old bare copy has savedAt 0.
    static func unwrap(_ stored: String) -> (value: String, savedAt: TimeInterval) {
        guard stored.hasPrefix(marker) else { return (stored, 0) }
        let rest = stored.dropFirst(marker.count)
        guard let nl = rest.firstIndex(of: "\n"), let t = TimeInterval(rest[..<nl]) else { return (stored, 0) }
        return (String(rest[rest.index(after: nl)...]), t)
    }
}

/// Keychain first, with a file copy in the app's container. When both exist and differ, the newer one is used.
public final class SecretStore: @unchecked Sendable {
    public enum Saved: Equatable, Sendable { case both, keychainOnly, fileOnly }

    let keychain: KeychainBackend
    let files: SecretFiles
    let now: @Sendable () -> Date
    private let lock = NSLock()

    public init(keychain: KeychainBackend, files: SecretFiles, now: @escaping @Sendable () -> Date = { Date() }) {
        self.keychain = keychain; self.files = files; self.now = now
    }

    /// Saves (or, for nil/empty, removes) a secret. Throws a plain reason only when it could be kept nowhere.
    @discardableResult
    public func save(_ value: String?, account: String) throws -> Saved {
        lock.lock(); defer { lock.unlock() }
        guard let value, !value.isEmpty else {
            keychain.delete(account: account)
            files.delete(account: account)
            return .both
        }
        let stored = SecretEnvelope.wrap(value, savedAt: now())
        let status = keychain.write(stored, account: account)
        // Only trust the Keychain if the value reads back.
        let inKeychain = status == 0 && keychain.read(account: account).value == stored
        var fileError: Error?
        do { try files.write(stored, account: account) } catch { fileError = error }
        switch (inKeychain, fileError == nil) {
        case (true, true): return .both
        case (true, false):
            // Don't leave an older file copy that could later be read back.
            files.delete(account: account)
            return .keychainOnly
        case (false, true):
            // Don't leave an older Keychain copy around if it can be removed.
            keychain.delete(account: account)
            return .fileOnly
        case (false, false):
            throw FriendlyError("Rocket couldn't save your sign-in on this iPhone.",
                                action: "OK",
                                detail: "\(Self.keychainReason(status)) The backup file couldn't be written either: \(fileError?.localizedDescription ?? "unknown").")
        }
    }

    public func read(account: String) -> String? {
        lock.lock(); defer { lock.unlock() }
        let kc = keychain.read(account: account).value.flatMap { $0.isEmpty ? nil : SecretEnvelope.unwrap($0) }
        let fl = files.read(account: account).map { SecretEnvelope.unwrap($0) }
        switch (kc, fl) {
        case (nil, nil):
            return nil
        case (let k?, nil):
            try? files.write(SecretEnvelope.wrap(k.value, savedAt: Date(timeIntervalSince1970: k.savedAt)), account: account)
            return k.value
        case (nil, let f?):
            _ = keychain.write(SecretEnvelope.wrap(f.value, savedAt: Date(timeIntervalSince1970: f.savedAt)), account: account)
            return f.value
        case (let k?, let f?):
            if k.value == f.value { return k.value }
            // They disagree: the one saved later wins, and the older copy is brought up to date.
            // Same date (two old bare copies): the file wins, because the Keychain is the one a re-signed
            // install can refuse to update.
            if f.savedAt >= k.savedAt {
                _ = keychain.write(SecretEnvelope.wrap(f.value, savedAt: Date(timeIntervalSince1970: f.savedAt)), account: account)
                return f.value
            }
            try? files.write(SecretEnvelope.wrap(k.value, savedAt: Date(timeIntervalSince1970: k.savedAt)), account: account)
            return k.value
        }
    }

    /// The Keychain's status in plain words.
    public static func keychainReason(_ status: Int32) -> String {
        switch status {
        case 0: return "The Keychain saved it but couldn't read it back."
        case -34018: return "iPhone wouldn't let this copy of Rocket use the Keychain (the install is missing its Keychain permission, error -34018)."
        case -25308: return "The Keychain was locked (error -25308)."
        case -25299: return "The Keychain already had an entry it couldn't replace (error -25299)."
        case -25291, -25293: return "The Keychain isn't available right now (error \(status))."
        default: return "The Keychain refused it (error \(status))."
        }
    }
}
