import Foundation
import RocketCore

/// Settings › Delete all my data.
extension AppModel {
    func wipePlan() async throws -> WipePlan {
        if demo {
            return WipePlan.make(login: user?.login ?? "you", projects: projects.projects, siteDescription: WipePlan.siteDescription,
                                 secretNames: SecretName.all, supabaseRef: "demo")
        }
        guard let api, let login = user?.login else { throw FriendlyError("Sign in to GitHub first.") }
        let site = try? await api.repo(owner: login, name: "\(login.lowercased()).github.io")
        var names: [String] = []
        if let k = Keychain.get(.e2bKeysProjectKey) { names = (try? await E2BAPI(apiKey: k).secretNames()) ?? [] }
        var ref: String?
        if let t = Keychain.get(.supabaseToken) { ref = (try? await SupabaseAPI(token: t).findRocketApps())?.id }
        return WipePlan.make(login: login, projects: projects.projects, siteDescription: site?.description, secretNames: names, supabaseRef: ref, flyComputer: buildComputer.onSprite)
    }

    /// Computers first (so nothing writes back), then keys, the database, the repositories, and this phone last.
    func deleteAllMyData(_ plan: WipePlan, progress: @escaping (String) -> Void) async -> WipeOutcome {
        var o = WipeOutcome()
        guard !demo else { o.done = plan.lines; return o }
        let login = user?.login ?? ""
        progress("Stopping your computers…")
        for item in [Keychain.Item.e2bKeysProjectKey, .e2bSandboxesProjectKey] {
            guard let k = Keychain.get(item) else { continue }
            let e2b = E2BAPI(apiKey: k)
            for s in (try? await e2b.list()) ?? [] where s.metadata?["app"] == "rocket" || s.sandboxID == buildComputer.sandboxId {
                do { try await e2b.kill(s.sandboxID); o.done.append("Computer \(s.sandboxID)") }
                catch { o.left.append(.init(what: "Computer \(s.sandboxID)", why: (error as? FriendlyError)?.message ?? "\(error)", link: URL(string: "https://e2b.dev/dashboard"))) }
            }
        }
        if plan.flyComputer {
            progress("Clearing Rocket's computer…")
            do {
                guard await buildComputer.ensureReady(self) else { throw FriendlyError("Rocket's computer isn't connected.") }
                _ = try await buildComputer.call("POST", "/data/wipe", ["confirm": WipePlan.confirmWord])
                o.done.append("Rocket's computer on Fly.io")
            } catch {
                o.left.append(.init(what: "Rocket's computer on Fly.io", why: (error as? FriendlyError)?.message ?? "\(error)", link: nil))
            }
        }
        progress("Removing locked keys…")
        if let k = Keychain.get(.e2bKeysProjectKey) {
            let e2b = E2BAPI(apiKey: k)
            for n in plan.secrets {
                do { try await e2b.deleteSecret(n); o.done.append("Key \(n)") }
                catch { o.left.append(.init(what: "Key \(n)", why: (error as? FriendlyError)?.message ?? "\(error)", link: URL(string: "https://e2b.dev/dashboard"))) }
            }
        }
        if let ref = plan.supabaseRef, let t = Keychain.get(.supabaseToken) {
            progress("Deleting the database…")
            do { try await SupabaseAPI(token: t).deleteProject(ref: ref); o.done.append("Database rocket-apps") }
            catch { o.left.append(.init(what: "Database rocket-apps", why: (error as? FriendlyError)?.message ?? "\(error)", link: URL(string: "https://supabase.com/dashboard/project/\(ref)/settings/general"))) }
        }
        if let api {
            // rocket-data goes last, so a stop halfway still leaves the list of what's left.
            for r in plan.allRepos.filter({ $0 != RocketDataRepo.name }) + [RocketDataRepo.name] {
                progress("Deleting \(r)…")
                let owner = plan.owner(of: r, login: login, storage: projects.projects.first { $0.repo == r }.flatMap { repoOwner($0) } ?? storageOwner ?? login)
                do { try await api.deleteRepo(owner: owner, name: r); o.done.append("Repository \(r)") }
                catch { o.left.append(.init(what: "Repository \(r)", why: (error as? FriendlyError)?.message ?? "\(error)", link: URL(string: "https://github.com/\(owner)/\(r)/settings"))) }
            }
        }
        // This iPhone is cleared when the result is closed (so you can still read what's left).
        return o
    }

    func wipePhone() {
        for c in settings.connections { Keychain.set(nil, account: "ai.\(c.id)") }
        Keychain.wipeAll()
        clearCache()
        if let id = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: id) }
        forgetSignIn()
        projects = ProjectsIndex(); settings = Settings()
        roadmaps = [:]
        phase = .signIn
    }
}
