import Foundation

/// Where an account's rocket-data is. GitHub keeps a repository's id when it moves to another account or an
/// organization, so remembering it finds the storage again wherever it went.
public struct StoragePlace: Codable, Equatable, Sendable {
    public var id: Int
    public var owner: String
    public init(id: Int, owner: String) { self.id = id; self.owner = owner }
    init(_ r: GitHubRepo) { self.init(id: r.id, owner: r.owner) }

    static func key(_ login: String) -> String { "storage." + login.lowercased() }
    public static func load(_ login: String, _ d: UserDefaults = .standard) -> StoragePlace? {
        d.data(forKey: key(login)).flatMap { try? JSONDecoder().decode(StoragePlace.self, from: $0) }
    }
    public func save(_ login: String, _ d: UserDefaults = .standard) { d.set(try? JSONEncoder().encode(self), forKey: Self.key(login)) }
}

extension GitHubRepo {
    /// The account it's in, from its full name.
    public var owner: String { String(fullName.split(separator: "/").first ?? "") }
}

extension GitHubAPI {
    /// A repository by its id: the same one after a move or a new name. nil when it's gone or this sign-in can't see it.
    public func repo(id: Int) async throws -> GitHubRepo? {
        let r = try await request("GET", "/repositories/\(id)")
        if r.status == 404 { return nil }
        return try Self.decode(GitHubRepo.self, r, "read the repository")
    }
}

extension RocketDataRepo {
    /// This account's rocket-data isn't where Rocket can be sure of it. It's said, never answered with a new, empty
    /// one: that would look like every app is gone, and hide the real one if it was only moved (25 Dec).
    public struct NotFound: Error, Equatable, Sendable {
        /// The signed-in account.
        public var login: String
        /// Another account with a rocket-data that this sign-in can see.
        public var elsewhere: String?
        /// There's one in the signed-in account too, but it's empty or not the one this phone used.
        public var hasOther: Bool

        public init(login: String, elsewhere: String? = nil, hasOther: Bool = false) {
            self.login = login; self.elsewhere = elsewhere; self.hasOther = hasOther
        }

        public var friendly: FriendlyError {
            FriendlyError(elsewhere.map { "Rocket's storage is now in “\($0)” on GitHub." } ?? "Rocket can't find its storage on GitHub.",
                          detail: elsewhere == nil
                            ? "It may have moved to an account Rocket isn't allowed into yet, or it was renamed or deleted. Rocket didn't change anything and didn't make a new one."
                            : "If that's yours, use it there and your apps and chats come back. Rocket didn't change anything and didn't make a new one.")
        }
    }

    /// What this phone remembers of the account's storage from before.
    public struct Memory: Sendable {
        public var place: StoragePlace?
        public var projects: [Project]
        /// This phone has used this account's storage, even if it doesn't know where it was.
        public var hadOne: Bool
        public init(place: StoragePlace? = nil, projects: [Project] = [], hadOne: Bool = false) {
            self.place = place; self.projects = projects; self.hadOne = hadOne || place != nil || !projects.isEmpty
        }
    }

    /// Opens the account's rocket-data, wherever it is, and makes one only for an account that never had any.
    /// `startOver`: the owner chose the one in their own account, or a new empty one there.
    public static func open(api: GitHubAPI, login: String, memory: Memory, startOver: Bool = false) async throws -> (repo: RocketDataRepo, place: StoragePlace, result: Bootstrap) {
        if !startOver, let found = try await find(api: api, login: login, memory: memory) {
            let repo = RocketDataRepo(api: api, owner: found.owner)
            return (repo, found, try await repo.openExisting())
        }
        let result = try await RocketDataRepo(api: api, owner: login).bootstrap()
        guard let made = try await api.repo(owner: login, name: name) else { throw NotFound(login: login) }
        return (RocketDataRepo(api: api, owner: made.owner), StoragePlace(made), result)
    }

    /// nil only when the account never had one.
    static func find(api: GitHubAPI, login: String, memory: Memory) async throws -> StoragePlace? {
        // The one this phone used, by its id, whichever account it's in now.
        if let known = memory.place, let r = try await api.repo(id: known.id), r.name == name { return StoragePlace(r) }
        let own = try await api.repo(owner: login, name: name)
        if let own {
            // GitHub followed the old address to where it moved, or it's the one this phone used.
            if own.owner.lowercased() != login.lowercased() || own.id == memory.place?.id { return StoragePlace(own) }
            if memory.place == nil, try await !RocketDataRepo(api: api, owner: login).projects().projects.isEmpty { return StoragePlace(own) }
        }
        // Empty, though this phone knows apps that were never deleted there: it's not the one they're in.
        var stranger = own != nil && memory.place != nil
        if own != nil, !stranger, !memory.projects.isEmpty {
            let gone = Set(try await RocketDataRepo(api: api, owner: login).deleted().projects)
            stranger = memory.projects.contains { !gone.contains($0.slug) }
            // Every app this phone knows was deleted there, so it is the one, whatever else shares its name.
            if let own, !stranger { return StoragePlace(own) }
        }
        // Not there, or it may not be the one: look in the other accounts this sign-in reaches.
        var elsewhere: [String] = []
        for full in try await api.reachableRepos() {
            let p = full.split(separator: "/").map(String.init)
            if p.count == 2, p[1] == name, p[0].lowercased() != login.lowercased() { elsewhere.append(p[0]) }
        }
        for owner in elsewhere where !memory.projects.isEmpty {
            // Holding this phone's own projects is proof enough; a namesake shared by someone else isn't it.
            let there = try await RocketDataRepo(api: api, owner: owner).projects().projects
            if there.contains(where: { a in memory.projects.contains { $0.slug == a.slug && abs($0.createdAt.timeIntervalSince(a.createdAt)) < 1 } }),
               let r = try await api.repo(owner: owner, name: name) { return StoragePlace(r) }
        }
        if let first = elsewhere.first { throw NotFound(login: login, elsewhere: first, hasOther: own != nil) }
        if let own, !stranger { return StoragePlace(own) }
        if own != nil || memory.hadOne { throw NotFound(login: login, hasOther: own != nil) }
        return nil
    }
}
