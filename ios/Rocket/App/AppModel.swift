import Foundation
import SwiftUI
import SwiftData
import UIKit
import RocketCore

/// A tiny local cache (SwiftData) so the app opens instantly and works offline for reading.
@Model
final class CacheEntry {
    @Attribute(.unique) var key: String
    var data: Data
    var updatedAt: Date
    init(key: String, data: Data) { self.key = key; self.data = data; self.updatedAt = Date() }
}

struct PendingUndo: Identifiable {
    let id = UUID()
    var text: String
    var undo: () -> Void
}

@MainActor
@Observable
final class AppModel {
    enum Phase: Equatable { case loading, signIn, signedInProblem, keys, limits, ready }

    var phase: Phase = .loading
    let demo: Bool
    let appearance: Appearance
    var user: GitHubUser?
    var token: GitHubToken?
    var welcomeBack = false
    var settings = Settings()
    /// How hard the AI thinks, remembered per project ("default" is the last one picked anywhere). Kept on this phone.
    var thinkingPicks: [String: String] = UserDefaults.standard.dictionary(forKey: "thinkingPicks") as? [String: String] ?? [:]
    var projects = ProjectsIndex()
    var roadmaps: [String: Roadmap] = [:]
    var threads: [String: [ChatMessage]] = [:] { didSet { if !demo { ChatStore.shared.save(threads: threads, activeChat: activeChat) } } }   // keyed by chat (thread) id; a project's first chat id is its slug
    var chatLists: [String: [ChatThread]] = [:]   // slug -> its chats
    var activeChat: [String: String] = [:] { didSet { if !demo { ChatStore.shared.save(threads: threads, activeChat: activeChat) } } }        // slug -> the chat on screen
    /// Chat ids deleted on this phone (tombstones, kept in UserDefaults). A deleted chat never comes
    /// back — not even the first chat (id == project slug) — until a brand-new chat is started.
    var deletedChatIds: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "deletedChatIds") ?? []) {
        didSet { UserDefaults.standard.set(Array(deletedChatIds), forKey: "deletedChatIds") }
    }
    /// job id -> the chat it answers in (kept on the phone with the running jobs)
    var jobThreads: [String: String] = [:] { didSet { if !demo { UserDefaults.standard.set(jobThreads, forKey: "bc.jobThreads") } } }
    /// Chats being named right now, and how many of the owner's messages each had when the AI last named it.
    @ObservationIgnored var namingNow: Set<String> = []
    @ObservationIgnored var namesAsked: [String: Int] = UserDefaults.standard.dictionary(forKey: "namesAsked") as? [String: Int] ?? [:] {
        didSet { if !demo { UserDefaults.standard.set(namesAsked, forKey: "namesAsked") } }
    }
    /// Names on their way to GitHub, those that didn't get there yet, and what GitHub still calls them (see `saving`).
    @ObservationIgnored var namesSaving: [String: Task<Void, Never>] = [:]
    @ObservationIgnored var namesUnsaved: [String: @MainActor () -> Void] = [:]
    @ObservationIgnored var namesBehind: [String: String] = [:]
    /// Apps from before build 209 whose name isn't the first words of their request (looked at once).
    @ObservationIgnored var namesChecked: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "namesChecked") ?? []) {
        didSet { if !demo { UserDefaults.standard.set(Array(namesChecked), forKey: "namesChecked") } }
    }
    var published: [String: URL] = [:]            // slug -> its web address on GitHub Pages
    /// What Rocket recorded spending this month, kept across launches. It used to start at zero on every launch (every
    /// new install), so the daily balance check blamed "something else" for Rocket's own spending.
    var spentThisMonth: Double = AppModel.savedSpend() {
        didSet { if !demo { UserDefaults.standard.set(["month": Self.monthKey(), "usd": spentThisMonth], forKey: "spentThisMonth") } }
    }
    static func monthKey(_ d: Date = Date()) -> String {
        let c = Calendar.current.dateComponents([.year, .month], from: d)
        return String(format: "%04d-%02d", c.year ?? 0, c.month ?? 0)
    }
    /// What Rocket recorded spending today, on this phone.
    private(set) var todaySpend: (day: Date, usd: Double) = {
        let d = UserDefaults.standard.dictionary(forKey: "spentToday")
        return (d?["day"] as? Date ?? .distantPast, d?["usd"] as? Double ?? 0)
    }()
    var spentToday: Double { demo ? 1.2 : Calendar.current.isDateInToday(todaySpend.day) ? todaySpend.usd : 0 }

    /// One AI call's cost, as it's reported.
    func spent(_ usd: Double) {
        guard usd > 0 else { return }
        todaySpend = (Date(), spentToday + usd)
        spentThisMonth += usd
        if !demo { UserDefaults.standard.set(["day": todaySpend.day, "usd": todaySpend.usd], forKey: "spentToday") }
    }
    static func savedSpend() -> Double {
        guard let d = UserDefaults.standard.dictionary(forKey: "spentThisMonth"), d["month"] as? String == monthKey() else { return 0 }
        return d["usd"] as? Double ?? 0
    }
    var problem: FriendlyError?
    /// Settings is open (your picture, top right).
    var settingsOpen = LaunchOptions.screen?.hasPrefix("settings") == true || LaunchOptions.screen?.contains("-skill") == true && LaunchOptions.screen?.hasPrefix("integrations") == true
    /// Fuel, opened from the gauge at the top.
    var fuelOpen = LaunchOptions.screen == "home-fuel"
    /// Connectors, opened from the message box's + menu (Settings has them as a page too).
    var connectorsOpen = LaunchOptions.screen == "integrations"
    /// Fly.io's connectors as Rocket's computer sees them (what can be connected, and what is).
    var flyCatalog: FlyCatalog?
    var flyProblem: String?
    /// How each AI provider connected through Fly.io is called (by Fly connection id), and why one's models didn't load.
    var flyRoutes: [String: FlyAIRoute] = [:]
    var flyModelProblems: [String: String] = [:]
    var flyLoadedAt: Date?
    /// Plan Mode for the next new app (Home's message box), before it has a project.
    static let newAppKey = "_new"
    /// The Undo bar at the bottom. It goes away by itself after a few seconds, whatever put it there
    /// (removing a Canvas item never cleared it, so it stayed on screen).
    var pendingUndo: PendingUndo? {
        didSet {
            guard let id = pendingUndo?.id, id != oldValue?.id else { return }
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(6))
                if self?.pendingUndo?.id == id { self?.pendingUndo = nil }
            }
        }
    }
    /// Deletes waiting out their Undo window, kept on the phone so they still happen after a relaunch.
    var pendingDeletes: [PendingDelete] = PendingDeletes.load() { didSet { PendingDeletes.save(pendingDeletes) } }
    private var clearingComputer = false
    var tokenPermissions: TokenPermissions?
    // Running and alerts (AppModel+Alerts.swift)
    /// The workspace tab a notification asked for when it opened a project.
    var openTabRequest: WorkspaceTab?
    /// A run that stopped at its own spending limit (Build all), waiting for Carry on.
    var limitPaused: [String: PausedRun] = [:]
    /// The Lock Screen banner ended while the build carries on: slug -> job.
    var liveStopped: [String: String] = [:]
    /// The last job each project started (what "carry on" re-runs).
    var lastJobs: [String: PausedRun] = [:]
    /// Chat replies that turned the last card green ("Roadmap finished" + More Ideas).
    var finishedReplies: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "finishedReplies") ?? [])
    /// Models each extra AI connection listed when its key was checked (connection id -> model ids).
    var connectionModels: [String: [String]] = UserDefaults.standard.dictionary(forKey: "connectionModels") as? [String: [String]] ?? [:] {
        didSet { UserDefaults.standard.set(connectionModels, forKey: "connectionModels") }
    }
    /// The E2B credit estimate (E2B has no balance API) and the daily OneProvider check.
    var e2bCredit: E2BCreditLedger = UserDefaults.standard.data(forKey: "e2bCredit").flatMap { try? JSONDecoder().decode(E2BCreditLedger.self, from: $0) }
        ?? (LaunchOptions.screen == "home-e2b-low" ? { var l = E2BCreditLedger(); l.usedUsd = 86; return l }() : E2BCreditLedger()) {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(e2bCredit), forKey: "e2bCredit") }
    }
    var spendGap: String? = LaunchOptions.screen == "home-e2b-low"
        ? "Your OneProvider balance dropped $6.40 since yesterday but Rocket recorded $2.10. Something else may be using the key." : nil
    /// Things already notified (one notification each).
    var notified: Set<String> = []
    var busy = false
    /// GitHub refused to make a repo: the help sheet with the fix and the make-it-yourself fallback.
    var repoBlocked: GitHubAPI.RepoCreationError?
    let buildComputer = BuildComputer()
    // Steps 4-9 (see AppModel+Steps.swift)
    var specs: [String: SpecInfo] = [:]          // milestone id -> its Guided spec
    var quickLists: [String: [SpecInfo.Step]] = [:]  // milestone id -> Quick Build 1–3 item checklist
    var canvases: [String: RocketCore.Canvas] = [:]
    /// New things on their way to the Canvas, and the ones Rocket is looking at right now (see AppModel+Canvas.swift).
    var canvasArriving: [String: [CanvasItem]] = [:]
    var canvasLooking: Set<String> = []
    /// Width over height of each Canvas picture, so the wall is laid out right before the pictures are read.
    var canvasShapes = UserDefaults.standard.dictionary(forKey: "canvasShapes") as? [String: Double] ?? [:]
    @ObservationIgnored var canvasSaving: [String: Int] = [:]
    /// How often a Canvas was changed here, so a copy fetched before a change doesn't undo it on the screen.
    @ObservationIgnored var canvasChanges: [String: Int] = [:]
    /// Looked at once since Rocket was opened, so a thing it can't make out isn't tried over and over.
    @ObservationIgnored var canvasLooked: Set<String> = []
    var previewURLs: [String: URL] = [:]
    var previewState: [String: String] = [:]     // slug -> "Starting…" etc.
    /// Built-in skills from the app until the build computer answers with the full list (yours included).
    var skills: [SkillInfo] = SkillInfo.bundled
    var integrations = IntegrationsFile()
    /// The signed-in account's GitHub repos (owner and collaborator, private included), newest push first.
    var githubRepos: [GitHubRepo]?
    var githubReposLoading = false
    var githubReposProblem: String?
    /// The OneProvider key's balance and when it runs out (keys last up to 90 days).
    var keyBalance: KeyBalance? = LaunchOptions.screen == "home-key-expiring"
        ? KeyBalance(balanceUsd: 41.2, expiresAt: Date().addingTimeInterval(4.5 * 86_400), isActive: true) : nil
    /// Watched pages, their last check and the notes about what changed (Intelligence).
    var intelligence = Intelligence.Snapshot()
    /// What rides along with each chat message, per project (context meter breakdown).
    var contextParts: [String: [ContextPart]] = [:]

    /// Fuel: the real OneProvider prepaid balance, and the balance after the last top-up Rocket saw (for the fill bar).
    var prepaidFuel = UserDefaults.standard.data(forKey: "prepaidFuel").flatMap { try? JSONCoding.decoder.decode(PrepaidFuel.self, from: $0) } ?? PrepaidFuel()
    /// Per chat: the API's own token count from the last reply, and how many messages were on screen then.
    var contextMeasured: [String: [Int]] = UserDefaults.standard.dictionary(forKey: "contextMeasured") as? [String: [Int]] ?? [:]
    /// What each chat's context was made of on the last reply (the build computer's split: chat, work, tools, rules).
    var contextSplits: [String: [String: Int]] = UserDefaults.standard.dictionary(forKey: "contextSplits") as? [String: [String: Int]] ?? [:]
    /// Plan Mode per project: the AI plans, nothing changes until Build this plan.
    var planMode: [String: Bool] = UserDefaults.standard.dictionary(forKey: "planMode") as? [String: Bool] ?? (LaunchOptions.screen == "workspace-plan" ? ["club-scores": true] : [:])
    /// Replies written in Plan Mode (see `isPlan`).
    var planReplies: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "planReplies") ?? []).union(LaunchOptions.screen == "workspace-plan" ? ["demo-talk", "demo-plan"] : [])
    /// Messages waiting for the running job to finish (Queue, Stop & send), per project.
    var queuedChats: [String: [QueuedChat]] = LaunchOptions.screen == "workspace-steer" ? ["club-scores": [QueuedChat(text: "Then add a dark mode")]] : [:]
    /// Replies that are a failure line (they get Try again).
    var failedReplies: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "failedReplies") ?? []).union(LaunchOptions.screen == "workspace-chat-tools" ? ["demo-failed"] : [])
    /// Replies that saved a checkpoint but didn't make a new version of the app (a clone, an import, a plain answer).
    var notVersions: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "notVersions") ?? [])
    /// Tools each job used, kept from the job's end until its reply is recorded.
    var runTools: [String: [String]] = [:]

    func recordRunTools(job: String, tools: [String]) { runTools[job] = tools }
    /// A file shared to Rocket from another app ("Copy to Rocket"), waiting for a project.
    var incomingFile: IncomingFile? = LaunchOptions.screen == "copy-to-rocket" ? IncomingFile(name: "match-sheet.pdf", data: Data(count: 182_000)) : nil
    /// A phone read waiting for the owner (On this iPhone).
    var phoneRequest: PhoneRequest? = {
        switch LaunchOptions.screen {
        case "integrations-phone": return PhoneRequest(demo: "phone_calendar_events")
        case "integrations-phone-contacts": return PhoneRequest(demo: "phone_contacts_pick")
        case "integrations-phone-location": return PhoneRequest(demo: "phone_location_now")
        default: return nil
        }
    }()
    var jobTick: [String: Int] = [:]             // bumps when a job in that project finishes
    var pendingSends: [String: PendingSend] = [:]
    var dataLayouts: [String: DataLayout] = [:]
    var supabaseProject: SupabaseProject?
    var supabaseUsage: SupabaseUsage?
    var keepAliveStatus: KeepAlive.Status?
    var keepAliveProblem: String?

    /// Brett's own GitHub App (rocket-tterb). A client ID isn't a secret; built in so sign-in is one tap.
    static let builtInClientId = "Iv23liVtujUOdcurDdtw"
    /// GitHub's page for letting Rocket's GitHub App into an account and its repositories.
    var giveAccessURL: URL {
        URL(string: githubClientId == Self.builtInClientId ? "https://github.com/apps/rocket-tterb/installations/new" : "https://github.com/settings/installations")!
    }
    private var clientIdStorage: String = ""
    var githubClientId: String {
        get { clientIdStorage }
        set { clientIdStorage = newValue; UserDefaults.standard.set(newValue, forKey: "github.clientId") }
    }

    private var modelContext: ModelContext?

    init(demo: Bool, appearance: Appearance) {
        self.demo = demo
        self.appearance = appearance
        let saved = UserDefaults.standard.string(forKey: "github.clientId") ?? ""
        self.clientIdStorage = saved.isEmpty ? Self.builtInClientId : saved
        // Older themes (Soft Matcha, Warm Paper) fall back to System.
        if UserDefaults.standard.bool(forKey: "darkFirst"), let t = ThemeChoice(rawValue: UserDefaults.standard.string(forKey: "theme") ?? "") { appearance.theme = Self.switchTheme(t) }
        buildComputer.projectName = { [weak self] slug in self?.projects.projects.first { $0.slug == slug }?.name }
        buildComputer.live.onEndedEarly = { [weak self] job, slug in
            guard let self, self.buildComputer.runningJob[slug] == job else { return }
            self.liveStopped[slug] = job
        }
        if !demo { Notifier.shared.setUp(self); BackgroundWork.model = self }
    }

    /// rocket://project/<slug> (from the Lock Screen build card) opens that project.
    var openRequest: String?
    func handle(url: URL) {
        if url.isFileURL { receive(file: url); return }
        guard url.scheme == "rocket", url.host == "project", let slug = url.pathComponents.dropFirst().first,
              projects.projects.contains(where: { $0.slug == slug }) else { return }
        openRequest = slug
    }

    func attach(_ context: ModelContext) { modelContext = context }

    // MARK: Services

    var api: GitHubAPI? { token.map { GitHubAPI(token: $0.accessToken, session: session) } }
    var dataRepo: RocketDataRepo? {
        guard let api, let owner = storageOwner else { return nil }
        return RocketDataRepo(api: api, owner: owner)
    }

    /// Where the account's rocket-data is. It can be in an organization, so its owner isn't always who's signed in.
    var storage: StoragePlace?
    /// The account rocket-data and the projects' repositories are in. (The published site is always `user.login`'s.)
    var storageOwner: String? { storage?.owner ?? user?.login }
    /// Older projects with a repository of their own that stayed behind when the storage moved: slug to account.
    @ObservationIgnored private var repoOwners: [String: String] = [:]
    /// The account this project's code is in.
    func repoOwner(_ p: Project) -> String? { (p.isBranchProject ? nil : repoOwners[p.slug]) ?? storageOwner }

    private func findRepoOwners(_ api: GitHubAPI) async {
        repoOwners = [:]
        guard let storage = storage?.owner, let login = user?.login, storage.lowercased() != login.lowercased() else { return }
        // They were made in the signed-in account. For one that moved, GitHub answers with where it is now.
        for p in projects.projects where !p.isBranchProject {
            if let r = try? await api.repo(owner: login, name: p.repo) { repoOwners[p.slug] = r.owner }
        }
    }

    /// rocket-data wasn't where it should be; the owner picks what to do (`useStorage`, `startWithEmptyStorage`, Try again).
    var storageMissing: RocketDataRepo.NotFound?

    /// What Rocket's computer needs to open the storage.
    var storageForComputer: [String: Any] {
        var b: [String: Any] = ["owner": storageOwner ?? ""]
        if let login = user?.login { b["login"] = login }
        return b
    }

    // MARK: Start-up

    func start() async {
        if demo { loadDemo(); return }
        loadCache()
        guard let raw = Keychain.get(.githubToken), let t = try? JSONCoding.decoder.decode(GitHubToken.self, from: Data(raw.utf8)) else {
            phase = .signIn
            return
        }
        token = t
        correctKindFromPrefix()
        startSession(token ?? t)
        await keepSignInFresh()
        await afterSignIn()
        // Not while signed out: that backup would hold nothing and still count as this week's.
        if weeklyBackupDue, phase == .ready, !signInEnded { _ = try? await makeWeeklyBackup() }
    }

    // MARK: The sign-in while Rocket is open (it lasts 8 hours; GitHubSession renews it)

    /// GitHub no longer accepts the sign-in and it couldn't be renewed. Screens say so and offer `signInAgain()`.
    var signInEnded = false
    @ObservationIgnored private var session: GitHubSession?
    @ObservationIgnored private var sessionId = UUID()

    private func startSession(_ t: GitHubToken) {
        let clientId = githubClientId
        let id = UUID()
        sessionId = id
        signInEnded = false
        session = GitHubSession(token: t, renew: { old in
            // Leaving the app mid-renewal could lose the answer, and the old sign-in is already used up by then.
            let time = await BackgroundTime("Renew the GitHub sign-in")
            defer { Task { await time.end() } }
            return try await GitHubDeviceFlow(clientId: clientId).refresh(old)
        }, changed: { [weak self] change in await self?.signInChanged(change, id) })
    }

    private func signInChanged(_ change: GitHubSession.Change, _ id: UUID) {
        // A call still under way from the sign-in before this one says nothing about this one.
        guard id == sessionId else { return }
        switch change {
        case .renewed(let t):
            // The old refresh token is used up now, so the new one must be kept.
            do { try storeToken(t) } catch { show(error) }
        case .ended:
            signInEnded = true
            if phase == .ready, problem == nil { problem = .signInEnded() }
        case .working:
            signInEnded = false
        }
    }

    /// Renews the sign-in when it's about to run out (Rocket opened, came back to the front, or hands it to its computer).
    func keepSignInFresh() async { _ = try? await session?.current() }

    /// Sign in again without signing out: the chats, apps and keys on this iPhone stay.
    func signInAgain() {
        problem = nil
        settingsOpen = false
        connectorsOpen = false
        signInProblem = ""
        phase = .signIn
    }

    /// The sign-in screen was opened over an account that's still on this iPhone, so there's an app to go back to.
    var canPutOffSignIn: Bool { (token != nil || demo) && user != nil && !finishingSignIn }
    func putOffSignIn() {
        cancelSignIn()
        signInProblem = ""
        if signedInProblem != nil { phase = .signedInProblem } else { decidePhase() }
    }

    /// A saved "pasted token" label can be wrong (for example when an older copy was read back).
    /// GitHub's prefix settles it, and the corrected copy is saved.
    func correctKindFromPrefix() {
        guard var t = token, let k = GitHubToken.kindFromPrefix(t.accessToken), k != t.kind else { return }
        t.kind = k
        try? storeToken(t)
    }

    /// Keeps the token in memory and on the phone. Throws a plain reason if it could be saved nowhere;
    /// the token still works for this session either way.
    func storeToken(_ t: GitHubToken) throws {
        let changed = token?.accessToken != nil && token?.accessToken != t.accessToken
        var t = t
        if let k = GitHubToken.kindFromPrefix(t.accessToken) { t.kind = k }
        token = t
        if changed { Task { await buildComputer.updateGitHubSecret(t.accessToken) } }
        let d = try JSONCoding.encoder.encode(t)
        try Keychain.save(String(decoding: d, as: UTF8.self), for: .githubToken)
    }

    // MARK: GitHub sign-in (device flow). It lives here, not in the screen, so leaving to approve in Safari can never end it.

    var deviceCode: DeviceCode?
    var signInLine = ""
    var signInTrouble = false
    /// A plain reason the last sign-in ended, shown with Try again.
    var signInProblem = ""
    /// The token arrived; Rocket is setting up the owner's data.
    var finishingSignIn = false
    @ObservationIgnored private var deviceSession: DeviceSignIn?
    @ObservationIgnored private var deviceTask: Task<Void, Never>?

    func beginSignIn() async {
        signInProblem = ""
        let clientId: String
        switch GitHubClientID.validate(githubClientId) {
        case .success(let c): clientId = c; githubClientId = c
        case .failure(let e): signInProblem = e.message; return
        }
        cancelSignIn()
        let flow = GitHubDeviceFlow(clientId: clientId)
        let code: DeviceCode
        do { code = try await flow.start() } catch { show(error); return }
        deviceCode = code
        signInLine = "Waiting for you to approve on GitHub…"
        signInTrouble = false
        let session = DeviceSignIn(flow: flow, code: code)
        deviceSession = session
        deviceTask = Task { [weak self] in
            let out = await session.run(progress: { p in Task { @MainActor [weak self] in
                guard let self, self.deviceSession === session else { return }
                self.signInLine = p.line; self.signInTrouble = p.trouble
            } })
            await self?.finishSignIn(out, session)
        }
    }

    private func finishSignIn(_ out: DeviceSignIn.Outcome, _ session: DeviceSignIn) async {
        guard deviceSession === session else { return }
        switch out {
        case .token(let t):
            deviceCode = nil
            finishingSignIn = true
            await signedIn(with: t)
            finishingSignIn = false
            deviceSession = nil
        case .cancelled: break
        case .expired: end(session, "The code ran out. Tap Sign in to get a new one.")
        case .denied: end(session, "Sign-in was cancelled on GitHub. Tap Sign in to try again.")
        case .failed(let why): end(session, why)
        }
    }

    private func end(_ session: DeviceSignIn, _ message: String) {
        deviceCode = nil; deviceSession = nil; signInProblem = message
    }

    func cancelSignIn() {
        deviceSession?.stop()
        deviceTask?.cancel()
        deviceSession = nil
        deviceCode = nil
    }

    /// Back from Safari (or the app came to the front): ask GitHub right now.
    func checkSignInNow() { deviceSession?.nudge() }

    func signedIn(with t: GitHubToken) async {
        signInProblem = ""
        let clean = GitHubToken(accessToken: t.accessToken.trimmingCharacters(in: .whitespacesAndNewlines), expiresAt: t.expiresAt,
                                refreshToken: t.refreshToken, refreshExpiresAt: t.refreshExpiresAt, kind: t.kind)
        guard !clean.accessToken.isEmpty else { signInProblem = "Paste a GitHub token first."; return }
        // A new sign-in may be a different account: find it from this token.
        if token?.accessToken != clean.accessToken { accountBefore = user ?? accountBefore; user = nil }
        startSession(clean)
        do { try storeToken(clean) } catch {
            // Still signed in for now; say plainly that it won't be remembered.
            let f = (error as? FriendlyError) ?? FriendlyError("Rocket couldn't save your sign-in on this iPhone.", detail: "\(error)")
            problem = FriendlyError(f.message + " You're signed in for now, but you'll need to sign in again next time.", action: "OK", detail: f.detail)
        }
        await afterSignIn()
    }

    /// The last thing that stopped setup after sign-in, shown with Try again (never a silent return to Welcome).
    var signedInProblem: FriendlyError?
    /// Whose chats and projects are on this iPhone while a new sign-in is being looked up.
    @ObservationIgnored private var accountBefore: GitHubUser?

    /// `startOver`: the owner chose an empty storage in their own account (see `startWithEmptyStorage`).
    func afterSignIn(startOver: Bool = false) async {
        guard let api else { phase = .signIn; return }
        busy = true
        defer { busy = false }
        signedInProblem = nil
        storageMissing = nil
        let out = await SignInFinish.run(cachedUser: user, fetchUser: { try await api.user() }, load: { me in
            let before = self.user ?? self.accountBefore
            self.accountBefore = nil
            // Signed in as someone else: nothing of the account before stays on screen.
            if let before, before.id != me.id { self.leaveAccount(); self.forgetUnsaved(); self.settings = Settings() }
            let same = before?.id == me.id
            let memory = RocketDataRepo.Memory(place: StoragePlace.load(me.login), projects: same ? self.projects.projects : [],
                                               hadOne: same && self.settings.sourceLimitsConfirmed)
            self.user = me
            self.storage = memory.place
            self.saveCache()
            self.tokenPermissions = try? await api.permissions(kind: self.token?.resolvedKind ?? "app")
            let (repo, place, result) = try await RocketDataRepo.open(api: api, login: me.login, memory: memory, startOver: startOver)
            if let was = memory.place, was.id != place.id { self.forgetUnsaved() }
            place.save(me.login)
            self.storage = place
            self.welcomeBack = (result == .welcomeBack) && !Keychain.has(.oneproviderKey)
            self.settings = try await repo.settings()
            self.projects = try await repo.projects()
            self.forgetChatsOfOthers(memory.projects)
            await self.findRepoOwners(api)
            self.hidePending()
            await self.runPendingDeletes(all: true)
            self.applySettingsAppearance()
            self.saveCache()
        })
        switch out {
        case .ready(let me):
            user = me
            decidePhase()
            // Ask First was the old default, and it stopped every file change for a tap (19 Dec): Auto-Run once.
            if !demo, settings.runMode == .askFirst, !UserDefaults.standard.bool(forKey: "runMode.autoOnce") {
                UserDefaults.standard.set(true, forKey: "runMode.autoOnce")
                Task { await updateSettings("rocket: auto-run") { $0.runMode = .autoRun } }
            }
            // Rocket's computer on Fly.io is always there: connect right after sign-in, not at the first message.
            if phase == .ready, !demo, buildComputer.sandboxId != nil || buildComputer.onSprite, buildComputer.blocker(for: self) == nil {
                Task { await buildComputer.setUp(self) }
            }
        case .inWithProblem(let me, let f):
            user = me
            problem = f
            decidePhase()
        case .problem(let f):
            signedInProblem = f
            phase = .signedInProblem
        case .repoBlocked(let e, let me):
            if let me { user = me }
            repoBlocked = e
            signedInProblem = FriendlyError("Rocket couldn't set up your private data repository on GitHub.", detail: e.githubMessage)
            phase = .signedInProblem
        case .storageMissing(let n, let me):
            user = me
            storageMissing = n
            signedInProblem = n.friendly
            phase = .signedInProblem
        case .signInAgain(let f):
            signInProblem = f.message
            phase = .signIn
        }
    }

    /// The storage turned up in another account and the owner said it's theirs.
    func useStorage(in owner: String) async {
        guard let api, let login = user?.login else { return }
        do {
            guard let r = try await api.repo(owner: owner, name: RocketDataRepo.name) else {
                throw FriendlyError("Rocket can't open the storage in “\(owner)” any more.")
            }
            if (storage ?? StoragePlace.load(login))?.id != r.id { forgetUnsaved() }
            StoragePlace(id: r.id, owner: r.owner).save(login)
        } catch {
            signedInProblem = SignInFinish.friendly(error)
            return
        }
        await afterSignIn()
    }

    /// The owner chose to go on with an empty storage in their own account. The old one, wherever it is, isn't touched.
    func startWithEmptyStorage() async {
        forgetUnsaved()
        await afterSignIn(startOver: true)
    }

    /// Deletions and names still waiting to be saved were for the storage before: they never touch an app of the same name in another one.
    private func forgetUnsaved() {
        pendingDeletes = []
        namesUnsaved = [:]; namesBehind = [:]
    }

    /// After the owner fixed the GitHub App or made the repo by hand.
    func retryAfterRepoHelp() async {
        let name = repoBlocked?.name
        repoBlocked = nil
        if name == RocketDataRepo.name || user == nil || phase == .signedInProblem { await afterSignIn() }
    }

    func decidePhase() {
        if demo {
            // Demo mode has no keys or token; only walk forward through the onboarding screens.
            if phase == .limits, settings.sourceLimitsConfirmed { phase = .ready }
            return
        }
        if token == nil { phase = .signIn }
        else if !Keychain.has(.oneproviderKey) || (!BuildComputer.machineURLSet && !Keychain.has(.e2bKeysProjectKey)) { phase = .keys }
        else if !settings.sourceLimitsConfirmed { phase = .limits }
        else { phase = .ready }
    }

    func signOut() {
        Keychain.set(nil, for: .githubToken)
        forgetSignIn()
        saveCache()
        leaveAccount()
        phase = .signIn
    }

    func forgetSignIn() {
        token = nil
        session = nil
        sessionId = UUID()
        signInEnded = false
        user = nil
        accountBefore = nil
        storage = nil
        signedInProblem = nil
        storageMissing = nil
    }

    /// The chats leave this phone too (Rocket's computer and GitHub have them), so another account never sees them.
    private func leaveAccount() {
        projects = ProjectsIndex()
        storage = nil
        repoOwners = [:]
        namesUnsaved = [:]; namesBehind = [:]
        githubRepos = nil
        githubReposProblem = nil
        tokenPermissions = nil
        forgetChats()
    }

    // MARK: Settings

    func saveKeys(oneprovider: String?, e2bKeys: String?, e2bSandboxes: String?) {
        if let oneprovider, !oneprovider.isEmpty { Keychain.set(oneprovider.trimmingCharacters(in: .whitespacesAndNewlines), for: .oneproviderKey) }
        if let e2bKeys, !e2bKeys.isEmpty { Keychain.set(e2bKeys.trimmingCharacters(in: .whitespacesAndNewlines), for: .e2bKeysProjectKey) }
        if let e2bSandboxes, !e2bSandboxes.isEmpty { Keychain.set(e2bSandboxes.trimmingCharacters(in: .whitespacesAndNewlines), for: .e2bSandboxesProjectKey) }
        welcomeBack = false
        decidePhase()
    }

    func updateSettings(_ message: String, _ change: @escaping (inout Settings) -> Void) async {
        change(&settings)
        saveCache()
        guard !demo, let repo = dataRepo else { decidePhase(); return }
        do {
            settings = try await repo.updateSettings(message, change)
        } catch { show(error) }
        decidePhase()
    }

    func setTheme(_ t: ThemeChoice) {
        appearance.theme = t
        UserDefaults.standard.set(t.rawValue, forKey: "theme")
        Self.applyWindowStyle(t)
        Task { await updateSettings("rocket: theme") { $0.theme = t } }
    }

    private func applySettingsAppearance() {
        // Rocket is dark first: phones that followed the system get the dark look once, and can switch back.
        if !demo, !UserDefaults.standard.bool(forKey: "darkFirst") {
            UserDefaults.standard.set(true, forKey: "darkFirst")
            if Self.switchTheme(settings.theme) == .system { settings.theme = .dark; setTheme(.dark) }
        }
        appearance.theme = Self.switchTheme(settings.theme)
        UserDefaults.standard.set(appearance.theme.rawValue, forKey: "theme")
        Self.applyWindowStyle(appearance.theme)
    }

    /// Sets the style on every window so open sheets (like Settings) switch at the same moment as the app behind them.
    @MainActor static func applyWindowStyle(_ t: ThemeChoice) {
        let style: UIUserInterfaceStyle = t == .dark ? .dark : (t == .light ? .light : .unspecified)
        for scene in UIApplication.shared.connectedScenes {
            guard let ws = scene as? UIWindowScene else { continue }
            for w in ws.windows { w.overrideUserInterfaceStyle = style }
        }
    }

    /// The appearance switch offers System, Dark and Light; any other saved theme becomes Automatic.
    static func switchTheme(_ t: ThemeChoice) -> ThemeChoice {
        [.system, .dark, .light].contains(t) ? t : .system
    }

    // MARK: Projects

    /// `nameSource`: the owner typed or chose it, unless it's one Rocket made up.
    func createProject(name: String, mode: BuildMode, nameSource: NameSource = .owner, firstMessage: String?) async -> Project? {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return nil }
        busy = true
        defer { busy = false }
        if demo {
            var p = Project(slug: Slug.make(clean), name: clean, repo: Slug.repoName(for: Slug.make(clean)), nameSource: nameSource)
            p.mode = mode
            projects.projects.append(p)
            if let firstMessage { addLocalMessage(firstMessage, to: p.slug) }
            return p
        }
        guard let repo = dataRepo else { return nil }
        do {
            let p = try await repo.createProject(name: clean, mode: mode, nameSource: nameSource, chats: Set(threads.keys).union(chatLists.keys).union(activeChat.keys))
            projects = try await repo.projects()
            hidePending()
            if let firstMessage { addLocalMessage(firstMessage, to: p.slug) }
            saveCache()
            return p
        } catch let e as GitHubAPI.RepoCreationError {
            repoBlocked = e
            return nil
        } catch {
            show(error)
            return nil
        }
    }

    private func mutateProject(_ slug: String, _ message: String, _ change: @escaping (inout Project) -> Void) {
        if let i = projects.projects.firstIndex(where: { $0.slug == slug }) {
            change(&projects.projects[i])
            projects.projects[i].updatedAt = Date()
        }
        saveCache()
        guard !demo, let repo = dataRepo else { return }
        Task {
            do {
                take(try await repo.updateProjects(message) { idx in
                    if let i = idx.projects.firstIndex(where: { $0.slug == slug }) {
                        change(&idx.projects[i])
                        idx.projects[i].updatedAt = Date()
                    }
                }, from: repo)
            } catch { show(error) }
        }
    }

    /// The list as GitHub has it after a change, unless someone else signed in or the storage changed meanwhile.
    func take(_ saved: ProjectsIndex, from repo: RocketDataRepo) {
        guard repo.owner == storageOwner else { return }
        projects = saved
        hidePending()
        saveCache()
    }

    func togglePin(_ p: Project) { mutateProject(p.slug, "rocket: pin \(p.slug)") { $0.pinned.toggle() } }

    func rename(_ p: Project, to name: String) {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { return }
        mutateProject(p.slug, "rocket: rename \(p.slug)") { $0.name = n; $0.nameSource = NameSource.owner.rawValue }
        buildComputer.live.rename(p.slug, to: n)
    }

    func setMode(_ p: Project, _ m: BuildMode) { mutateProject(p.slug, "rocket: mode \(p.slug)") { $0.mode = m } }

    /// Delete = hide now; after the 5-second Undo window its data really leaves rocket-data (a tombstone in
    /// deleted.json first, then its code branch, Canvas files, folder, chats and index line) and Rocket's
    /// computer. An app with its own repository has that archived instead (rule 50).
    /// The delete is kept on the phone until it succeeds, so closing Rocket inside the window can't lose it.
    func delete(_ p: Project) {
        let pending = PendingDelete(kind: "project", slug: p.slug, chatIds: chats(p.slug).map(\.id), repo: p.repo,
                                    branchProject: p.isBranchProject, name: p.name, due: Date().addingTimeInterval(5))
        pendingDeletes.append(pending)
        hidePending()
        if activeChat[p.slug] != nil { activeChat[p.slug] = nil }
        pendingUndo = PendingUndo(text: "“\(p.name)” deleted") { [weak self] in
            guard let self else { return }
            self.pendingDeletes.removeAll { $0.id == pending.id }
            if let i = self.projects.projects.firstIndex(where: { $0.slug == p.slug }) { self.projects.projects[i].archived = p.archived }
            self.pendingUndo = nil
        }
        scheduleDeletes(undoId: pendingUndo?.id)
    }

    /// Hides anything waiting to be deleted (a refresh or the cache would otherwise show it again).
    func hidePending() {
        let gone = PendingDeletes.hiddenProjects(pendingDeletes)
        guard !gone.isEmpty else { return }
        for i in projects.projects.indices where gone.contains(projects.projects[i].slug) { projects.projects[i].archived = true }
    }

    private func scheduleDeletes(undoId: UUID?) {
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard let self else { return }
            if let undoId, self.pendingUndo?.id == undoId { self.pendingUndo = nil }
            await self.runPendingDeletes()
        }
    }

    /// Runs the deletes whose Undo window is over (all of them at launch). A failure is shown, never silent,
    /// and the delete stays on the list to try again.
    func runPendingDeletes(all: Bool = false) async {
        defer { Task { await clearDeletedFromComputer() } }
        let due = pendingDeletes.filter { $0.kind != PendingDeletes.computer && (all || $0.due <= Date()) }
        guard !due.isEmpty else { return }
        if demo {
            for d in due {
                if d.kind == "project" { projects.projects.removeAll { $0.slug == d.slug } }
                else if let c = d.chatId { chatLists[d.slug] = chats(d.slug).filter { $0.id != c } }
            }
            pendingDeletes.removeAll { p in due.contains { $0.id == p.id } }
            return
        }
        guard let repo = dataRepo, let api, storageOwner != nil else {
            problem = FriendlyError("Rocket couldn't delete “\(due[0].name)” yet: it isn't connected to GitHub.",
                                    action: "OK")
            return
        }
        let result = await PendingDeletes.run(due, repo: repo, all: true)
        pendingDeletes.removeAll { p in due.contains { $0.id == p.id } && !result.left.contains { $0.id == p.id } }
        for d in due where !result.left.contains(where: { $0.id == d.id }) {
            if d.kind == "project" {
                let owner = repoOwners[d.slug] ?? storageOwner ?? ""
                pendingDeletes.append(PendingDeletes.computerCopy(of: d))
                projects.projects.removeAll { $0.slug == d.slug }
                for id in Set(d.chatIds + [d.slug] + (chatLists[d.slug] ?? []).map(\.id)) { threads[id] = nil }
                chatLists[d.slug] = nil
                activeChat[d.slug] = nil
                buildComputer.forgetRun(d.slug)
                roadmaps[d.slug] = nil
                canvases[d.slug] = nil
                if !d.branchProject, !d.repo.isEmpty { try? await api.setArchived(owner: owner, name: d.repo, true) }
            } else if let c = d.chatId {
                threads[c] = nil
                chatLists[d.slug] = chats(d.slug).filter { $0.id != c }
                if activeChat[d.slug] == c { activeChat[d.slug] = nil }
                contextMeasured[c] = nil
                UserDefaults.standard.set(contextMeasured, forKey: "contextMeasured")
            }
        }
        saveCache()
        if let first = result.errors.first {
            let (d, e) = first
            problem = FriendlyError("Rocket couldn't delete “\(d.name)” from GitHub. It stays hidden here and Rocket tries again the next time it opens.",
                                    action: "OK", detail: e.localizedDescription)
        }
    }

    /// Removes deleted projects from Rocket's computer. One it can't reach now stays on the list for the next launch.
    private func clearDeletedFromComputer() async {
        guard !demo, !clearingComputer else { return }
        clearingComputer = true
        defer { clearingComputer = false }
        var failed: (PendingDelete, Error)?
        var tried = Set<String>()
        // Looks again each time round, so an app deleted meanwhile is cleared too.
        while let d = pendingDeletes.first(where: { $0.kind == PendingDeletes.computer && !tried.contains($0.id) }) {
            tried.insert(d.id)
            // No computer set up (or an old throwaway one that isn't running): there's no copy to remove.
            guard buildComputer.onSprite || buildComputer.isReady else { pendingDeletes.removeAll { $0.id == d.id }; continue }
            do {
                guard await buildComputer.ensureReady(self) else { throw FriendlyError("Rocket's computer isn't connected.") }
                try await buildComputer.call("POST", "/projects/delete", ["slug": d.slug, "chatIds": d.chatIds])
                // A build that was saving at that very moment may have put the code back on GitHub: remove it again.
                try await dataRepo?.removeProjectBranch(d.slug)
                openedProjects.remove(d.slug)
                pendingDeletes.removeAll { $0.id == d.id }
            } catch { failed = failed ?? (d, error) }
        }
        if let (d, e) = failed {
            problem = FriendlyError("“\(d.name)” is deleted from GitHub, but Rocket couldn't clear its copy on Rocket's computer yet. Rocket tries again the next time it opens.",
                                    action: "OK", detail: (e as? FriendlyError)?.message ?? e.localizedDescription)
        }
    }

    /// Settings › Old deleted apps: what's left of apps deleted earlier.
    func leftovers() async throws -> [Leftover] {
        if demo { return [Leftover(slug: "old-scores")] }
        guard let repo = dataRepo else { throw FriendlyError("Sign in to GitHub first.") }
        return try await repo.leftovers()
    }

    /// Erases the chosen ones for good, here and on Rocket's computer. Returns those that didn't go, with why.
    func eraseLeftovers(_ list: [Leftover], progress: (String) -> Void) async -> [(Leftover, String)] {
        guard !demo else { return [] }
        guard let repo = dataRepo else { return list.map { ($0, "Rocket isn't connected to GitHub.") } }
        var failed: [(Leftover, String)] = []
        for l in list {
            progress("Erasing \(l.name)…")
            do {
                try await repo.eraseLeftover(l.slug)
                let copy = PendingDeletes.computerCopy(of: PendingDelete(kind: "project", slug: l.slug, chatIds: [l.slug], name: l.name, due: Date()))
                if !pendingDeletes.contains(where: { $0.id == copy.id }) { pendingDeletes.append(copy) }
            } catch { failed.append((l, (error as? FriendlyError)?.message ?? error.localizedDescription)) }
        }
        Task { await clearDeletedFromComputer() }
        return failed
    }

    /// Renames one chat (its title in the project's chat list).
    func renameChat(_ slug: String, _ id: String, to name: String) {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { return }
        var list = chats(slug)
        guard let i = list.firstIndex(where: { $0.id == id }) else { return }
        list[i].title = n
        list[i].titleSource = NameSource.owner.rawValue
        chatLists[slug] = list
        guard !demo, let repo = dataRepo else { return }
        let all = list
        Task {
            do {
                try await repo.updateChats(slug, "rocket: rename chat \(id)") { f in
                    if let j = f.chats.firstIndex(where: { $0.id == id }) { f.chats[j].title = n; f.chats[j].titleSource = NameSource.owner.rawValue } else if let c = all.first(where: { $0.id == id }) { f.chats.append(c) }
                }
            } catch { show(error) }
        }
    }

    /// Deletes one chat, whole, after a 5-second Undo: its messages, its line in the project's chat
    /// list, and (once the window is over) its folder and a tombstone in rocket-data, so nothing
    /// brings it back. The first chat is deleted the same way as any other chat — it does not
    /// stay listed, empty. Undo inside the window puts it back.
    func deleteChat(_ slug: String, _ id: String) {
        let savedList = chats(slug), savedMessages = threads[id]
        threads[id] = nil
        chatLists[slug] = savedList.filter { $0.id != id }
        if activeChat[slug] == id { activeChat[slug] = nil }
        contextMeasured[id] = nil
        UserDefaults.standard.set(contextMeasured, forKey: "contextMeasured")
        deletedChatIds.insert(id)
        let title = savedList.first { $0.id == id }?.title ?? "Chat"
        let pending = PendingDelete(kind: "chat", slug: slug, chatId: id, name: title, due: Date().addingTimeInterval(5))
        pendingDeletes.append(pending)
        pendingUndo = PendingUndo(text: "“\(title)” deleted") { [weak self] in
            self?.pendingDeletes.removeAll { $0.id == pending.id }
            self?.deletedChatIds.remove(id)
            self?.chatLists[slug] = savedList
            self?.threads[id] = savedMessages
            self?.pendingUndo = nil
        }
        scheduleDeletes(undoId: pendingUndo?.id)
    }

    /// Start a brand-new chat in a project, with a fresh id — never the deleted first chat's id,
    /// so a new chat after a delete is not mistaken for the deleted one (or dropped by the
    /// build computer as a deleted thread).
    func startFreshChat(_ slug: String) -> String {
        let id = UUID().uuidString.lowercased()
        activeChat[slug] = id
        var list = chats(slug)
        list.append(ChatThread(id: id, projectSlug: slug, title: Naming.newChat, titleSource: .draft))
        chatLists[slug] = list
        threads[id] = []
        return id
    }

    // MARK: Chat (local until the build computer is connected)

    /// The chat on screen for a project (its first chat until another is opened).
    func chatKey(_ slug: String) -> String { activeChat[slug] ?? slug }
    func chats(_ slug: String) -> [ChatThread] {
        let gone = PendingDeletes.hiddenChats(pendingDeletes).union(deletedChatIds)
        if let list = chatLists[slug] { return list.filter { !gone.contains($0.id) } }
        if deletedChatIds.contains(slug) { return [] }
        return [ChatThread(id: slug, projectSlug: slug, title: Naming.firstChat)]
    }
    func currentChat(_ slug: String) -> ChatThread? { chats(slug).first { $0.id == chatKey(slug) } }

    @discardableResult
    func addLocalMessage(_ text: String, to slug: String, thread: String? = nil) -> ChatMessage {
        let key = thread ?? chatKey(slug)
        var list = threads[key] ?? []
        let m = ChatMessage(threadId: key, parentId: list.last?.id, role: .owner, provenance: .owner,
                            text: SecretScrubber.scrub(text))
        list.append(m)
        threads[key] = list
        return m
    }


    // MARK: Quick Build through the build computer (build step 3)

    var openedProjects: Set<String> = []

    func sendChat(_ text: String, slug: String, milestoneId: String?, skill: String? = nil, images: [Data] = [], files: [PickedFile] = [], planOnly: Bool? = nil) async {
        var clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.isEmpty, !images.isEmpty || !files.isEmpty {
            clean = files.isEmpty ? (images.count == 1 ? "(photo)" : "(\(images.count) photos)") : "(\(files.map(\.name).joined(separator: ", ")))"
        }
        guard !clean.isEmpty, projects.projects.contains(where: { $0.slug == slug }) else { return }
        // The chat on screen was deleted: start a brand-new one instead of writing into the deleted thread.
        if deletedChatIds.contains(chatKey(slug)) { _ = startFreshChat(slug) }
        let key = chatKey(slug)
        var shown = clean
        if !images.isEmpty { shown += "\n📎 \(images.count) photo\(images.count == 1 ? "" : "s")" }
        for f in files { shown += "\n📎 \(f.name)" }
        let mine = addLocalMessage(shown, to: slug)
        if !images.isEmpty { await SentPhotos.keep(images, for: mine.id) }
        if demo { return }
        await deliver(PendingSend(text: clean, milestoneId: currentChat(slug)?.isFork == true ? nil : milestoneId, skill: skill, images: images, files: files,
                                  threadId: key, messageId: mine.id, parentId: mine.parentId, planOnly: planOnly ?? (planMode[slug] == true)), slug: slug)
    }

    /// A request waiting for the build computer; sent as soon as it's up (no setup steps for the owner).
    struct PendingSend: Equatable {
        var text: String; var milestoneId: String?; var skill: String?; var images: [Data] = []; var files: [PickedFile] = []
        var threadId: String? = nil; var messageId: String? = nil; var parentId: String? = nil
        var planOnly = false
    }

    /// Sets the build computer up if needed (progress shows in the chat), then sends.
    func deliver(_ send: PendingSend, slug: String) async {
        guard let p = projects.projects.first(where: { $0.slug == slug }) else { return }
        let bc = buildComputer
        guard await bc.ensureReady(self) else { pendingSends[slug] = send; return }
        pendingSends[slug] = nil
        let key = send.threadId ?? chatKey(slug)
        var prior = ChatContext.visible(threads[key] ?? [], chat: chats(slug).first { $0.id == key })
        if prior.last?.role == .owner, prior.last?.text.hasPrefix(SecretScrubber.scrub(send.text)) == true { prior.removeLast() }
        // The whole chat goes; the build computer sums up older turns itself when they near the
        // model's window. Only a byte budget (under its 5 MB request limit, leaving room for
        // pictures) drops the oldest turns of a very long chat.
        var budget = 2_500_000, start = prior.endIndex
        while start > prior.startIndex {
            let cost = prior[prior.index(before: start)].text.utf8.count + 64
            if cost > budget { break }
            budget -= cost; start = prior.index(before: start)
        }
        let history = prior[start...].compactMap { m -> [String: String]? in
            switch m.role {
            case .owner: return ["role": "user", "content": m.text]
            case .assistant: return ["role": "assistant", "content": m.text]
            case .summary: return ["role": "user", "content": (m.id.hasPrefix("compact-") ? "Summary of the earlier part of this chat (drafted by the assistant):\n" : "Summary of the chat this one continues (drafted by the assistant):\n") + m.text]
            default: return nil
            }
        }
        do {
            if !openedProjects.contains(slug) {
                var open: [String: Any] = ["owner": repoOwner(p) ?? "", "repo": p.repo, "slug": slug]
                if let b = p.branch { open["branch"] = b }
                try await bc.call("POST", "/projects/open", open)
                openedProjects.insert(slug)
            }
            var body: [String: Any] = [
                "slug": slug, "message": send.text, "spentUsd": spentThisMonth,
                "timeZone": settings.timeZone, "askFirst": settings.runMode == .askFirst, "history": history,
                "phoneTools": PhoneGroup.on.map(\.rawValue),
            ]
            body["threadId"] = key
            if let id = send.messageId { body["messageId"] = id }
            if let id = send.parentId { body["parentId"] = id }
            if let m = send.milestoneId { body["milestoneId"] = m }
            if let s = send.skill { body["skill"] = s }
            if send.planOnly { body["planOnly"] = true }
            if !send.images.isEmpty { body["images"] = send.images.map { ["mime": "image/jpeg", "b64": $0.base64EncodedString()] } }
            if !send.files.isEmpty { body["files"] = send.files.map { ["name": $0.name, "b64": $0.data.base64EncodedString()] } }
            addBuilder(slug, to: &body)
            Task { await self.nameThings(slug, chat: key) }
            let r = try await bc.call("POST", "/quick-build", body)
            if let job = r["jobId"] as? String { jobThreads[job] = key; bc.track(job, for: slug) }
        } catch {
            show(error)
        }
    }

    /// "Try again" on the build computer card: set it up, then send whatever was waiting.
    func retryBuildComputer() async {
        await buildComputer.setUp(self)
        guard buildComputer.isReady else { return }
        for (slug, send) in pendingSends { await deliver(send, slug: slug) }
    }

    func stopChat(slug: String) async {
        guard let job = buildComputer.runningJob[slug] else { return }
        _ = try? await buildComputer.call("POST", "/jobs/\(job)/stop")
    }

    /// Called by the build computer when a change finishes or fails.
    func finishChat(slug: String, event: WorkerEvent) {
        // A run ended by deleting its app: its chat must not come back on this phone.
        if pendingDeletes.contains(where: { $0.slug == slug && $0.kind == PendingDeletes.computer }) { return }
        let key = event.threadId ?? jobThreads.removeValue(forKey: event.jobId) ?? chatKey(slug)
        jobThreads[event.jobId] = nil
        var list = threads[key] ?? []
        var text = event.text
        if let sha = event.commitSha { text += "\n\nSaved as a checkpoint (\(sha.prefix(7)))." }
        let reply = ChatMessage(id: event.replyId ?? UUID().uuidString.lowercased(), threadId: key, parentId: list.last?.id, role: .assistant, provenance: .agent,
                                text: SecretScrubber.scrub(text), commitSha: event.commitSha,
                                steps: event.steps, workedMs: event.workedMs, files: event.files)
        // The same reply read back again (after a reconnect, or already loaded from rocket-data) replaces itself.
        list.removeAll { $0.id == reply.id }
        if event.commitSha != nil, !RunOutcome.madeNewVersion(commitSha: event.commitSha, tools: runTools.removeValue(forKey: event.jobId) ?? [], appChanged: event.appChanged) {
            notVersions.insert(reply.id)
            UserDefaults.standard.set(Array(notVersions.suffix(500)), forKey: "notVersions")
        }
        list.append(reply)
        threads[key] = list
        if event.type == "failed" {
            failedReplies.insert(reply.id)
            UserDefaults.standard.set(Array(failedReplies.suffix(200)), forKey: "failedReplies")
        }
        if event.plan {
            planReplies.insert(reply.id)
            UserDefaults.standard.set(Array(planReplies.suffix(200)), forKey: "planReplies")
        }
        if let n = event.contextTokens { recordContext(key, slug: slug, tokens: n) }
        if let split = event.contextSplit {
            contextSplits[key] = split
            UserDefaults.standard.set(contextSplits, forKey: "contextSplits")
        }
        // Queue / Stop & send: the next waiting message goes now.
        if var q = queuedChats[slug], !q.isEmpty {
            let next = q.removeFirst()
            queuedChats[slug] = q
            Task { await self.sendChat(next.text, slug: slug, milestoneId: self.currentChat(slug)?.milestoneId, images: next.images, files: next.files) }
        }
        // Compacts on its own at 80% of the model's window.
        if key == chatKey(slug), contextFraction(slug) >= ChatContext.autoCompactAt, canCompact(slug) {
            Task { await self.compactChat(slug) }
        }
        if event.roadmapFinished {
            finishedReplies.insert(reply.id)
            UserDefaults.standard.set(Array(finishedReplies.suffix(200)), forKey: "finishedReplies")
        }
        if event.status == "paused_cap" { limitPaused[slug] = lastJobs[slug] ?? PausedRun(path: "/quick-build", extra: [:]) }
        if let c = event.costUsd { spent(c) }
        jobTick[slug, default: 0] += 1
        Task { await self.afterJob(slug) }
        saveCache()
    }

    func modelPayload(_ id: String?) -> [String: Any]? {
        guard let id else { return nil }
        var m: [String: Any] = ["id": id, "name": ModelName.pretty(id)]
        if let found = buildComputer.models.first(where: { $0.id == id }) {
            if let p = found.price {
                var price: [String: Any] = ["input": p.input, "output": p.output]
                if let r = p.cacheRead { price["cacheRead"] = r }
                if let w = p.cacheWrite { price["cacheWrite"] = w }
                m["price"] = price
            }
            if let c = found.contextLength { m["context"] = c }
        }
        return m
    }

    /// Claude models use OneProvider's Anthropic-style endpoint (prompt caching); others the OpenAI-style one.
    /// The thinking level in use for a project's chats, or nil when the chosen model has no switch.
    func thinking(_ slug: String?) -> ThinkingChoice? {
        guard let id = settings.builderModel else { return nil }
        let remembered = slug.flatMap { thinkingPicks[$0] } ?? thinkingPicks["default"]
        return Thinking.resolve(model: id, catalog: buildComputer.models.map(\.id), remembered: remembered, listed: buildComputer.models.effortTable)
    }

    func setThinking(_ label: String, for slug: String?) {
        if let slug { thinkingPicks[slug] = label }
        thinkingPicks["default"] = label
        UserDefaults.standard.set(thinkingPicks, forKey: "thinkingPicks")
    }

    /// The builder model, connection and thinking level every AI job sends (OneProvider's `reasoning_effort` rides on the model).
    func addBuilder(_ slug: String?, to body: inout [String: Any]) {
        guard let id = settings.builderModel else { return }
        let choice = thinking(slug)
        let use = choice?.modelId ?? id
        guard var m = modelPayload(use) else { return }
        if let e = choice?.effort { m["effort"] = e }
        if let e = Thinking.lightest(for: use, catalog: buildComputer.models.map(\.id), listed: buildComputer.models.effortTable) { m["lightEffort"] = e }
        // A model from a provider connected through Fly.io goes by that provider's own id. With no price listed, it
        // counts as free here rather than at a made-up price (its own site shows what it cost).
        if let f = FlyModels.split(use) {
            m["id"] = f.model
            if m["price"] == nil { m["price"] = ["input": 0, "output": 0] }
        }
        body["model"] = m
        body["connection"] = connection(for: use)
    }

    func connection(for id: String?) -> [String: Any] {
        if let id, let f = FlyModels.split(id), let r = flyRoutes[f.connection] {
            return ["id": "fly-\(f.connection)", "preset": "custom", "protocol": r.wire, "baseURL": r.baseURL, "name": r.name]
        }
        let claude = (id ?? "").lowercased().contains("claude")
        return ["id": claude ? "oneprovider" : "oneprovider-openai", "preset": "oneprovider",
                "protocol": claude ? "anthropic" : "openai", "baseURL": "https://api.oneprovider.dev/v1"]
    }

    // MARK: Roadmap

    func roadmap(for slug: String) -> Roadmap { roadmaps[slug] ?? Roadmap() }

    func loadRoadmap(_ slug: String) async {
        guard !demo, let repo = dataRepo else { return }
        if let r = try? await repo.roadmap(slug) { roadmaps[slug] = r }
    }

    func updateRoadmap(_ slug: String, _ message: String, _ change: @escaping (inout Roadmap) -> Void) {
        var r = roadmaps[slug] ?? Roadmap()
        change(&r)
        roadmaps[slug] = r
        guard !demo, let repo = dataRepo else { return }
        Task {
            do { roadmaps[slug] = try await repo.updateRoadmap(slug, message, change) } catch { show(error) }
        }
    }

    // MARK: Problems

    func show(_ error: Error) {
        if let f = error as? FriendlyError { problem = f }
        else if let r = error as? GitHubAPI.RepoCreationError { repoBlocked = r }
        else { problem = FriendlyError("Something went wrong.", detail: "\(error)") }
    }

    // MARK: Cache

    func saveCache() {
        guard let ctx = modelContext, !demo else { return }
        func put(_ key: String, _ data: Data?) {
            guard let data else { return }
            let fetch = FetchDescriptor<CacheEntry>(predicate: #Predicate { $0.key == key })
            if let e = try? ctx.fetch(fetch).first { e.data = data; e.updatedAt = Date() }
            else { ctx.insert(CacheEntry(key: key, data: data)) }
        }
        put("settings", try? JSONCoding.encoder.encode(settings))
        put("projects", try? JSONCoding.encoder.encode(projects))
        put("user", user.flatMap { try? JSONCoding.encoder.encode($0) } ?? Data())
        try? ctx.save()
    }

    /// Another storage can have an app under the same short name: the chats here belong to the one from before, so they go.
    /// Told apart by when they were made, like the storage itself (RocketDataRepo.find). Every other chat stays.
    private func forgetChatsOfOthers(_ before: [Project]) {
        for old in before {
            guard let now = project(old.slug), abs(now.createdAt.timeIntervalSince(old.createdAt)) >= 1 else { continue }
            for id in Set([old.slug] + (chatLists[old.slug] ?? []).map(\.id) + [activeChat[old.slug]].compactMap { $0 }) { threads[id] = nil }
            chatLists[old.slug] = nil
            activeChat[old.slug] = nil
        }
    }

    /// Chats and running jobs leave this phone: memory first, because changing them schedules a save.
    func forgetChats() {
        threads = [:]; chatLists = [:]; activeChat = [:]; jobThreads = [:]
        buildComputer.forgetRunning()
        ChatStore.shared.clear()
    }

    func clearCache() {
        forgetChats()
        canvases = [:]; canvasShapes = [:]
        UserDefaults.standard.removeObject(forKey: "canvasShapes")
        CanvasShelf.clear(); SentPhotos.clear()
        CrashReports.shared.clear()
        guard let ctx = modelContext else { return }
        for e in (try? ctx.fetch(FetchDescriptor<CacheEntry>())) ?? [] { ctx.delete(e) }
        try? ctx.save()
    }

    private func loadCache() {
        // The chats and the running jobs as they were when the app last closed (a crash included).
        if !demo, let snap = ChatStore.shared.load() {
            threads = snap.threads
            activeChat = snap.activeChat
        }
        // After the projects are read, so the Lock Screen card has the project's name.
        defer {
            if !demo {
                buildComputer.restoreRunning()
                let kept = UserDefaults.standard.dictionary(forKey: "bc.jobThreads") as? [String: String] ?? [:]
                jobThreads = kept.filter { buildComputer.runningJob.values.contains($0.key) }
            }
        }
        guard let ctx = modelContext else { return }
        let all = (try? ctx.fetch(FetchDescriptor<CacheEntry>())) ?? []
        for e in all {
            if e.key == "settings", let s = try? JSONCoding.decoder.decode(Settings.self, from: e.data) { settings = s }
            if e.key == "projects", let p = try? JSONCoding.decoder.decode(ProjectsIndex.self, from: e.data) { projects = p }
            if e.key == "user", let u = try? JSONCoding.decoder.decode(GitHubUser.self, from: e.data) { user = u; storage = StoragePlace.load(u.login) }
        }
        hidePending()
    }
}


/// A little more time from iOS to finish something small when the app is left halfway through it.
@MainActor final class BackgroundTime {
    private var id = UIBackgroundTaskIdentifier.invalid

    init(_ name: String) {
        // iOS closes an app that keeps the time past its end, so it's handed back then.
        id = UIApplication.shared.beginBackgroundTask(withName: name) { [weak self] in self?.end() }
    }

    func end() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}

/// A file from the share sheet. iOS copies it into Documents/Inbox; Rocket reads it and
/// deletes that copy straight away (rule 45), so nothing piles up on the phone.
struct IncomingFile: Identifiable, Equatable {
    let id = UUID()
    var name: String
    var data: Data
}

extension AppModel {
    static let incomingLimit = 100_000_000

    func receive(file url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer {
            if scoped { url.stopAccessingSecurityScopedResource() }
            let inbox = URL.documentsDirectory.appending(path: "Inbox", directoryHint: .isDirectory).standardizedFileURL.path
            if url.standardizedFileURL.path.hasPrefix(inbox) { try? FileManager.default.removeItem(at: url) }
        }
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard size <= Self.incomingLimit else {
            problem = FriendlyError("That file is too big for the Canvas (the limit is 100 MB).", action: "OK")
            return
        }
        guard let data = try? Data(contentsOf: url) else {
            problem = FriendlyError("Rocket couldn't read that file.", action: "OK")
            return
        }
        incomingFile = IncomingFile(name: url.lastPathComponent, data: data)
    }
}

extension AppModel {
    func loadGitHubRepos() async {
        if demo {
            githubRepos = DemoGitHubRepos.list
            return
        }
        guard let api else {
            githubReposProblem = "Sign in to GitHub to see your repos."
            return
        }
        githubReposLoading = true
        defer { githubReposLoading = false }
        do {
            githubRepos = try await api.userRepos()
            githubReposProblem = nil
        } catch let e as FriendlyError {
            githubReposProblem = e.message
        } catch {
            githubReposProblem = "Couldn't load your GitHub repos. Check your connection and try again."
        }
    }
}

/// Mock repos for the screenshot of the repo list.
enum DemoGitHubRepos {
    static let list: [GitHubRepo] = {
        let now = Date()
        let rows: [(String, Bool, String?, Double)] = [
            ("club-scores", false, "Scores and player stats for a five-a-side club", 0.2),
            ("grocery-list", true, "Shared shopping list", 5),
            ("pixel-runner", false, "A small endless runner game", 26),
            ("portfolio-site", false, "Personal portfolio", 24 * 6),
            ("rocket-notes", true, nil, 24 * 20),
        ]
        return rows.enumerated().map { i, r in
            var g = GitHubRepo(id: i + 1, name: r.0, fullName: "2c2bhdhw9z-cell/\(r.0)", private: r.1, htmlUrl: "https://github.com/2c2bhdhw9z-cell/\(r.0)")
            g.description = r.2
            g.pushedAt = now.addingTimeInterval(-r.3 * 3600)
            return g
        }
    }()
}
