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

    /// Fills in or makes rocket-data under `owner`. Never resets the cap. Whether a new one may be made at all is
    /// `open`'s decision: an account that had one never gets an empty one in its place.
    public func bootstrap() async throws -> Bootstrap {
        if try await api.repo(owner: owner, name: Self.name) != nil { return try await openExisting() }
        let repo = try await api.createPrivateRepo(name: Self.name, description: "Rocket's private data: settings, projects, chats, roadmaps, usage.")
        try? await api.addRepoToInstallations(repoId: repo.id)
        try await fillNewRepo()
        return .created
    }

    /// A rocket-data that's there. One made by hand (the fallback when GitHub won't let Rocket create it) is filled
    /// in, with no Welcome back.
    func openExisting() async throws -> Bootstrap {
        if try await api.getFile(owner: owner, repo: Self.name, path: "settings.json") != nil { return .welcomeBack }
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
    /// The slug is for good (its branch, chats and web address hang on it); the name can change any time.
    public func createProject(name: String, mode: BuildMode = .guided, nameSource: NameSource? = nil, chats: Set<String> = []) async throws -> Project {
        let taken = Set(try await projects().projects.map(\.slug) + (try await deleted().projects)).union(chats)
        var slug = Slug.make(name)
        if taken.contains(slug) {
            var n = 2
            while taken.contains("\(slug)-\(n)") { n += 1 }
            slug = "\(slug)-\(n)"
        }
        let branch = "project/\(slug)"
        if try await !api.branchExists(owner: owner, repo: Self.name, branch: branch) {
            try await api.createOrphanBranch(owner: owner, repo: Self.name, branch: branch,
                                             // A stand-in name isn't written into the app: the AI reads this file.
                                             files: ["README.md": nameSource == .draft ? "A Rocket project.\n" : "# \(name)\n\nA Rocket project.\n"],
                                             message: "rocket: start \(slug)")
        }
        let project = Project(slug: slug, name: name, repo: Self.name, mode: mode, branch: branch, nameSource: nameSource)
        try await updateProjects("rocket: add project \(slug)") { idx in
            idx.projects.removeAll { $0.slug == slug }
            idx.projects.append(project)
        }
        return project
    }
}
