import Foundation

/// One save in a project's history (from the build computer's /history).
public struct Checkpoint: Codable, Equatable, Identifiable, Sendable {
    public var sha: String
    public var at: Date
    public var subject: String
    public var id: String { sha }
    public init(sha: String, at: Date, subject: String) { self.sha = sha; self.at = at; self.subject = subject }
}

/// A problem recorded in rocket-data so it can be read and explained without opening logs.
public struct Problem: Codable, Equatable, Identifiable, Sendable {
    public var at: Date
    public var job: String?
    public var kind: String?
    public var message: String
    public var slug: String?
    public var id: String { "\(at.timeIntervalSince1970)-\(job ?? "")-\(message.prefix(40))" }
    public init(at: Date, job: String? = nil, kind: String? = nil, message: String, slug: String? = nil) {
        self.at = at; self.job = job; self.kind = kind; self.message = message; self.slug = slug
    }
}
