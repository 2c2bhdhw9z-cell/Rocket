import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Settings › Delete all my data (plan part 5H): Rocket's repositories and their releases, the database
/// project, the locked keys and computers on E2B, then everything on this phone.
public struct WipePlan: Equatable, Sendable {
    public var repos: [String]
    public var siteRepo: String?
    public var secrets: [String]
    public var supabaseRef: String?
    /// Rocket's computer on Fly.io: its copies of the projects, chats' work and installs are cleared (the computer stays).
    public var flyComputer = false

    public static let siteDescription = "Apps made with Rocket"

    /// Only Rocket's own repositories: rocket-data, each project's repo, and the Pages site if Rocket made it.
    public static func make(login: String, projects: [Project], siteDescription: String?, secretNames: [String], supabaseRef: String?, flyComputer: Bool = false) -> WipePlan {
        var seen = Set<String>()
        let repos = ([RocketDataRepo.name] + projects.map(\.repo)).filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
        let site = siteDescription == Self.siteDescription ? "\(login.lowercased()).github.io" : nil
        return WipePlan(repos: repos, siteRepo: site, secrets: secretNames.filter { $0.hasPrefix("rocket_") }.sorted(), supabaseRef: supabaseRef, flyComputer: flyComputer)
    }

    /// The account a repository is in: the published site is always the signed-in one's, the rest is where the storage is.
    public func owner(of repo: String, login: String, storage: String) -> String { repo == siteRepo ? login : storage }

    public var allRepos: [String] { repos + (siteRepo.map { [$0] } ?? []) }

    /// What the confirmation lists, in plain words.
    public var lines: [String] {
        var l = ["\(allRepos.count) GitHub \(allRepos.count == 1 ? "repository" : "repositories") with their files and versions: " + allRepos.joined(separator: ", ")]
        if siteRepo != nil { l.append("Your published apps (the github.io site Rocket made)") }
        if supabaseRef != nil { l.append("The rocket-apps database and everything in it") }
        if flyComputer { l.append("Everything on Rocket's computer on Fly.io: its copies of your projects, the chats' work and the app previews") }
        if !flyComputer || !secrets.isEmpty { l.append("\(secrets.count) locked \(secrets.count == 1 ? "key" : "keys") on E2B and every Rocket computer there") }
        l.append("Everything Rocket keeps on this iPhone: keys, settings and the offline copy")
        return l
    }

    public static let confirmWord = "DELETE"
    public static func confirmed(_ typed: String) -> Bool { typed.trimmingCharacters(in: .whitespaces) == confirmWord }
}

public struct WipeOutcome: Equatable, Sendable {
    public struct Left: Equatable, Sendable {
        public var what: String; public var why: String; public var link: URL?
        public init(what: String, why: String, link: URL?) { self.what = what; self.why = why; self.link = link }
    }
    public var done: [String] = []
    public var left: [Left] = []
    public init() {}

    public var summary: String {
        left.isEmpty ? "Everything is deleted." : "Deleted \(done.count) of \(done.count + left.count). What's left is listed below with why."
    }
}

extension GitHubAPI {
    /// DELETE /repos/{owner}/{repo}: 204 deleted, 404 already gone; 403 means the sign-in can't delete it.
    public func deleteRepo(owner: String, name: String) async throws {
        let r = try await request("DELETE", "/repos/\(owner)/\(name)")
        if r.status == 204 || r.status == 404 { return }
        if r.status == 403 { throw FriendlyError("GitHub didn't let this sign-in delete it.", detail: "HTTP 403") }
        throw FriendlyError("GitHub couldn't delete it.", detail: "HTTP \(r.status)")
    }
}

extension SupabaseAPI {
    /// DELETE /v1/projects/{ref}: permanent, with its backups.
    public func deleteProject(ref: String) async throws {
        let r = try await call("DELETE", "/v1/projects/\(ref)")
        guard r.ok || r.status == 404 else { throw FriendlyError("Supabase couldn't delete the database.", detail: "HTTP \(r.status)") }
    }
}
