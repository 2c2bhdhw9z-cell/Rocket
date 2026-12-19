import Foundation
import RocketCore

/// The chats on this iPhone, kept on disk so nothing is lost when the app is closed, crashes or is ended by iOS in the
/// background (19 Dec: after a crash mid-job the chat came back empty, because chats lived only in memory and
/// rocket-data on GitHub only gets them when a job ends). Writes are batched and happen off the main thread.
final class ChatStore: @unchecked Sendable {
    static let shared = ChatStore()

    struct Snapshot: Codable {
        var threads: [String: [ChatMessage]]
        var activeChat: [String: String]
    }

    private let queue = DispatchQueue(label: "rocket.chatstore", qos: .utility)
    private let lock = NSLock()
    private var pending: Snapshot?
    private var scheduled = false

    private var url: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appending(path: "chats.json")
    }

    /// The newest 300 messages of each of the 60 most recent chats.
    static func trimmed(_ threads: [String: [ChatMessage]]) -> [String: [ChatMessage]] {
        let recent = threads.sorted { ($0.value.last?.createdAt ?? .distantPast) > ($1.value.last?.createdAt ?? .distantPast) }.prefix(60)
        return Dictionary(uniqueKeysWithValues: recent.map { ($0.key, Array($0.value.suffix(300))) })
    }

    func save(threads: [String: [ChatMessage]], activeChat: [String: String]) {
        lock.lock()
        pending = Snapshot(threads: threads, activeChat: activeChat)
        let start = !scheduled
        scheduled = true
        lock.unlock()
        guard start else { return }
        queue.asyncAfter(deadline: .now() + 0.6) { [weak self] in self?.write() }
    }

    /// Right away (the app is going to the background).
    func flush() { queue.sync { write() } }

    private func write() {
        lock.lock()
        let snap = pending
        pending = nil
        scheduled = false
        lock.unlock()
        guard let snap else { return }
        let small = Snapshot(threads: Self.trimmed(snap.threads), activeChat: snap.activeChat)
        guard let data = try? JSONCoding.encoder.encode(small) else { return }
        try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    func load() -> Snapshot? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONCoding.decoder.decode(Snapshot.self, from: data)
    }

    func clear() {
        lock.lock(); pending = nil; lock.unlock()
        queue.sync { try? FileManager.default.removeItem(at: url) }
    }
}

/// A Bool that can be taken once, from any thread (a continuation resumed by whichever comes first).
final class Once: @unchecked Sendable {
    private let lock = NSLock()
    private var done = false
    func take() -> Bool { lock.lock(); defer { lock.unlock() }; if done { return false }; done = true; return true }
}
