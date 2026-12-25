import Foundation

/// The private rocket-data repository: settings, projects, chats, roadmaps, usage (rule 43).
public struct RocketDataRepo: Sendable {
    public static let name = "rocket-data"
    public var api: GitHubAPI
    public var owner: String

    public init(api: GitHubAPI, owner: String) { self.api = api; self.owner = owner }

    public enum Bootstrap: Equatable, Sendable {
        case created
        /// rocket-data already existed: "Welcome back: enter your keys again" (rule 60).
        case welcomeBack
    }

    /// rocket-data isn't where it belongs, though this account had one. Never answered with a new, empty one: that
    /// would look like every app is gone, and would hide the real one if it was only moved.
    public struct NotFound: Error, Equatable, Sendable {
        public var owner: String
        /// The account that has a rocket-data now, when this sign-in can see it.
        public var movedTo: String?

        public var friendly: FriendlyError {
            FriendlyError(movedTo.map { "Rocket's storage is now in “\($0)” on GitHub, and Rocket only looks for it in your own account, “\(owner)”." }
                            ?? "Rocket can't find its storage in your GitHub account, “\(owner)”. It may have been moved, renamed or deleted.",
                          detail: "Rocket didn't change anything, and didn't make a new empty one.")
        }
    }

    /// Never re-creates rocket-data or resets the cap. `hadOne`: this phone has used this account's rocket-data before,
    /// so not finding it is a problem to say, not a first sign-in. `startOver`: the owner chose a new, empty one.
    public func bootstrap(hadOne: Bool = false, startOver: Bool = false) async throws -> Bootstrap {
        if try await api.repo(owner: owner, name: Self.name) != nil {
            // Made by hand (the fallback when GitHub won't let Rocket create it): fill it in, no Welcome back.
            if try await api.getFile(owner: owner, repo: Self.name, path: "settings.json") != nil { return .welcomeBack }
            try await fillNewRepo()
            return .created
        }
        if !startOver {
            // A new phone doesn't know there was one: a rocket-data this sign-in reaches in another account says so.
            let movedTo = try await api.reachableRepos().map { $0.split(separator: "/") }
                .first { $0.count == 2 && $0[1] == Self.name && $0[0].lowercased() != owner.lowercased() }.map { String($0[0]) }
            if hadOne || movedTo != nil { throw NotFound(owner: owner, movedTo: movedTo) }
        }
        let repo = try await api.createPrivateRepo(name: Self.name, description: "Rocket's private data: settings, projects, chats, roadmaps, usage.")
        try? await api.addRepoToInstallations(repoId: repo.id)
        try await fillNewRepo()
        return .created
    }

    private func fillNewRepo() async throws {
        _ = try await api.update(Settings.self, owner: owner, repo: Self.name, path: "settings.json",
                                 message: "rocket: first settings", initial: Settings()) { _ in }
        _ = try await api.update(ProjectsIndex.self, owner: owner, repo: Self.name, path: "projects/index.json",
                                 message: "rocket: projects index", initial: ProjectsIndex()) { _ in }
    }

    public func settings() async throws -> Settings {
        guard let f = try await api.getFile(owner: owner, repo: Self.name, path: "settings.json") else { return Settings() }
        return (try? JSONCoding.decoder.decode(Settings.self, from: f.content)) ?? Settings()
    }

    @discardableResult
    public func updateSettings(_ message: String, _ change: (inout Settings) -> Void) async throws -> Settings {
        try await api.update(Settings.self, owner: owner, repo: Self.name, path: "settings.json", message: message,
                             initial: Settings(), change: change)
    }

    /// The index, minus anything deleted (deleted.json wins over a stale write from anywhere).
    public func projects() async throws -> ProjectsIndex {
        guard let f = try await api.getFile(owner: owner, repo: Self.name, path: "projects/index.json") else { return ProjectsIndex() }
        var idx = (try? JSONCoding.decoder.decode(ProjectsIndex.self, from: f.content)) ?? ProjectsIndex()
        let gone = Set(try await deleted().projects)
        idx.projects.removeAll { gone.contains($0.slug) }
        return idx
    }

    @discardableResult
    public func updateProjects(_ message: String, _ change: (inout ProjectsIndex) -> Void) async throws -> ProjectsIndex {
        try await api.update(ProjectsIndex.self, owner: owner, repo: Self.name, path: "projects/index.json", message: message,
                             initial: ProjectsIndex(), change: change)
    }

    public func roadmap(_ slug: String) async throws -> Roadmap {
        guard let f = try await api.getFile(owner: owner, repo: Self.name, path: "projects/\(slug)/roadmap.json") else { return Roadmap() }
        return (try? JSONCoding.decoder.decode(Roadmap.self, from: f.content)) ?? Roadmap()
    }

    @discardableResult
    public func updateRoadmap(_ slug: String, _ message: String, _ change: (inout Roadmap) -> Void) async throws -> Roadmap {
        try await api.update(Roadmap.self, owner: owner, repo: Self.name, path: "projects/\(slug)/roadmap.json",
                             message: message, initial: Roadmap(), change: change)
    }

    /// Create a project: NO new GitHub repo. Every project lives on its own branch of
    /// rocket-data (project/<slug>), so starting a chat never makes a rocket-p-* repo.
    /// A deleted project's name is never reused (its tombstone would hide the new one).
    public func createProject(name: String) async throws -> Project {
        let taken = Set(try await projects().projects.map(\.slug) + (try await deleted().projects))
        var slug = Slug.make(name)
        if taken.contains(slug) {
            var n = 2
            while taken.contains("\(slug)-\(n)") { n += 1 }
            slug = "\(slug)-\(n)"
        }
        let branch = "project/\(slug)"
        if try await !api.branchExists(owner: owner, repo: Self.name, branch: branch) {
            try await api.createOrphanBranch(owner: owner, repo: Self.name, branch: branch,
                                             files: ["README.md": "# \(name)\n\nA Rocket project.\n"],
                                             message: "rocket: start \(name)")
        }
        let project = Project(slug: slug, name: name, repo: Self.name, branch: branch)
        try await updateProjects("rocket: add project \(slug)") { idx in
            idx.projects.removeAll { $0.slug == slug }
            idx.projects.append(project)
        }
        return project
    }
}
