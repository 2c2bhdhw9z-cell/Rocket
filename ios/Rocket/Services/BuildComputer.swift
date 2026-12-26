import Foundation
import Security
import RocketCore

/// One live line from the build computer, shown in the chat while a change is building.
struct WorkerEvent: Identifiable, Equatable {
    /// The tool a progress step came from.
    var tool: String?
    let id = UUID()
    var type: String
    var text: String
    var jobId: String
    var requestId: String?
    var actionHash: String?
    var commitSha: String?
    var costUsd: Double?
    var threadId: String?
    var replyId: String?
    /// The API's token count for this chat after the reply (context meter).
    var contextTokens: Int?
    /// What that count is made of (chat, work, tools, rules), estimated by the build computer.
    var contextSplit: [String: Int]?
    /// A Plan Mode reply (it gets Build this plan when it holds one).
    var plan = false
    /// False when its checkpoint only holds what came with the chat (an attached photo).
    var appChanged = true
    /// The job's own result status (paused_cap, passed…).
    var status: String?
    var roadmapFinished = false
    /// A progress line's place in the step list: "thought", "tool" or "note".
    var kind: String?
    /// What a tool step was about (a path, a command, a search).
    var target: String?
    /// The step's whole command (or input) and its output, for opening the step.
    var input: String?
    var output: String?
    var ok = true
    /// The finished run's step list and how long it took (they go on the reply).
    var steps: [ChatStep]?
    var workedMs: Int?
    /// Files the AI sent with the reply.
    var files: [ChatFile]?
    /// A thought still streaming in (more of it arrives until the step ends).
    var streaming = false
}

/// The phone's side of the build computer (build step 2): creates, wakes and talks to it.
/// Keys never go to it directly: the phone stores them as locked E2B Secrets that E2B adds
/// to outgoing requests (rule 1).
@MainActor
@Observable
final class BuildComputer {
    enum Status: Equatable { case notSetUp, working(String), ready, failed(String) }

    static let templateID = "rocket-worker"
    var status: Status = .notSetUp
    /// The real reason behind the last failure, shown under "Details".
    var failureDetail: String?
    var events: [String: [WorkerEvent]] = [:]
    /// Tool names each running job used (to tell a clone or a plain answer from a new app version).
    var jobTools: [String: [String]] = [:]
    /// Jobs that build by their nature (play a milestone, publish): they show "Building" from the start.
    var buildJobs: Set<String> = []
    /// True only while the run really changes the app (it has written a file or run a build step, or it is a build job).
    /// A question answered by looking, searching and reading never shows a building state.
    func isBuilding(_ slug: String) -> Bool {
        guard let job = runningJob[slug] else { return false }
        return buildJobs.contains(job) || RunOutcome.changesFiles(tools: jobTools[job] ?? [])
    }
    var runningJob: [String: String] = [:] {
        didSet {
            // Kept on the phone, so a run still shows (and its end arrives) after the app was closed or crashed.
            UserDefaults.standard.set(runningJob, forKey: "bc.runningJob")
            // The screenshot run shows a build without a Lock Screen card or a notification prompt.
            guard !LaunchOptions.demo else { return }
            for (slug, job) in runningJob where oldValue[slug] != job {
                live.start(job: job, slug: slug, project: projectName?(slug) ?? slug, since: jobStarted[job])
                Notifier.shared.askOnce()
            }
        }
    }
    @ObservationIgnored let live = LiveBuilds()
    /// Jobs whose end was already shown, so an end read back after a reconnect never shows twice.
    @ObservationIgnored private var endedJobs: Set<String> = []
    /// Set by the app so the Lock Screen card shows the project's name.
    @ObservationIgnored var projectName: ((String) -> String?)?
    var models: [ProviderModel] = []
    /// OneProvider's models, and those of AI providers connected through Fly.io; `models` is both.
    private(set) var oneProviderModels: [ProviderModel] = []
    var flyModels: [ProviderModel] = [] { didSet { models = oneProviderModels + flyModels } }
    /// Why the model list couldn't load (shown in the model picker with Try again).
    var modelsProblem: String?
    /// Why the computer can't save to rocket-data on GitHub, or nil when it can.
    var storageProblem: StorageProblem?
    struct StorageProblem: Equatable {
        var message: String
        /// GitHub doesn't let the computer in; false when GitHub just couldn't be reached.
        var denied: Bool
    }
    /// Rocket's computer on Fly.io: what it is and which version of Rocket it runs (GET /status).
    var machine: MachineInfo?

    struct MachineInfo: Equatable {
        var cpus: Int?
        var memoryGB: Int?
        var diskFreeGB: Int?
        var diskTotalGB: Int?
        var os: String?
        var commit: String?

        init(_ st: [String: Any]) {
            let info = st["info"] as? [String: Any] ?? [:]
            cpus = info["cpus"] as? Int
            memoryGB = info["memoryGB"] as? Int
            let disk = info["disk"] as? [String: Any]
            diskFreeGB = disk?["freeGB"] as? Int
            diskTotalGB = disk?["totalGB"] as? Int
            os = info["os"] as? String
            commit = st["commit"] as? String
        }
    }

    /// Reads the computer's details for the Build computer page.
    func loadMachine() async {
        guard onSprite, isReady, let st = try? await call("GET", "/status") else { return }
        machine = MachineInfo(st)
    }

    /// Whose storage the computer works in, to open it again when the computer says it isn't open.
    @ObservationIgnored private weak var owner: AppModel?
    private var sandbox: E2BSandbox?
    private var socket: URLSessionWebSocketTask?
    private var heartbeat: Task<Void, Never>?

    var sandboxId: String? {
        get { UserDefaults.standard.string(forKey: "bc.sandbox") }
        set { UserDefaults.standard.set(newValue, forKey: "bc.sandbox") }
    }

    var isReady: Bool { status == .ready }

    /// Rocket's own computer on Fly.io (a Sprite), set up ahead of time and baked into the app: nothing to set up
    /// on the phone. It keeps every project, the AI's installs and its work between chats and updates.
    static var machineURL: URL? {
        let s = (Bundle.main.object(forInfoDictionaryKey: "RocketMachineURL") as? String ?? "").trimmingCharacters(in: .whitespaces)
        return s.hasPrefix("https://") ? URL(string: s) : nil
    }
    var onSprite: Bool { Self.machineURL != nil }
    /// The same, for screens that don't hold a BuildComputer (Keys, onboarding).
    nonisolated static var machineURLSet: Bool {
        ((Bundle.main.object(forInfoDictionaryKey: "RocketMachineURL") as? String) ?? "").hasPrefix("https://")
    }

    // MARK: Set up

    /// Rule 50: the build computer never gets a token that can administer repositories.
    func blocker(for app: AppModel) -> String? {
        if app.demo { return nil }
        guard app.token != nil else { return "Sign in to GitHub first." }
        // The Fly.io computer holds its keys in Fly's vault: the phone only proves it's the owner.
        if onSprite { return nil }
        // Either sign-in can build: the build computer only ever gets git access for the owner's repos
        // (no GitHub API key there; see BuildComputerNetwork).
        if !Keychain.has(.oneproviderKey) { return "Add your OneProvider key in Settings." }
        if !Keychain.has(.e2bKeysProjectKey) { return "Add your E2B keys-project key in Settings." }
        return nil
    }

    /// Ready to use, setting it up first when needed (or waiting for a setup already under way).
    /// Failures stay on `status`, which the chat shows with a Try again button.
    func ensureReady(_ app: AppModel) async -> Bool {
        if app.demo { return false }
        if isReady { return true }
        if case .working = status {
            while case .working = status { try? await Task.sleep(for: .milliseconds(400)) }
            return isReady
        }
        await setUp(app)
        return isReady
    }

    func setUp(_ app: AppModel) async {
        if case .working = status { return }
        if app.demo { status = .failed("Demo mode: no build computer."); return }
        if let b = blocker(for: app) { status = .failed(b); return }
        // The computer is handed this sign-in, so it must be one that lasts.
        await app.keepSignInFresh()
        if let url = Self.machineURL { await setUpSprite(app, url: url); return }
        guard let e2bKey = Keychain.get(.e2bKeysProjectKey), let ai = Keychain.get(.oneproviderKey), let gh = app.token?.accessToken else { return }
        let e2b = E2BAPI(apiKey: e2bKey)
        do {
            failureDetail = nil
            status = .working("Locking your keys away…")
            try await e2b.putSecret(SecretName.oneprovider, value: ai)
            // The API key slot is no longer used on the build computer (git only); clear an old value.
            try? await e2b.putSecret(SecretName.githubBearer, value: "unused")
            try await e2b.putSecret(SecretName.githubBasic, value: Data("x-access-token:\(gh)".utf8).base64EncodedString())
            if let sbx = Keychain.get(.e2bSandboxesProjectKey) { try await e2b.putSecret(SecretName.e2bSandboxesKey, value: sbx) }

            status = .working("Getting the AI ready…")
            await loadModels(app)

            let secret = Self.workerSecret()
            var claimed = false
            // Rocket builds its own build computer on E2B with your key: nothing to set up on GitHub.
            let current = UserDefaults.standard.string(forKey: Self.builtKey) == Self.commit
            if !current, let old = sandboxId {
                // This version of Rocket needs a newer build computer; the old one is retired (your work lives on GitHub).
                try? await e2b.kill(old)
                sandboxId = nil
            }
            try await ensureTemplate(e2b, force: !current)
            if let old = sandboxId, let existing = try? await e2b.get(old), existing.sandboxID == old {
                status = .working("Waking up…")
                sandbox = try await e2b.connect(old)
                // Older versions blocked name lookups; give a woken computer today's internet rules.
                try? await e2b.updateNetwork(old, network)
                try await waitForHealth()
                claimed = try await claim(secret)
                if !claimed { try? await e2b.kill(old); sandboxId = nil }
            }
            if !claimed {
                status = .working("Starting up…")
                let s = try await e2b.createBuildComputer(
                    templateID: Self.templateID, network: network,
                    env: [:], metadata: ["app": "rocket", "kind": "build-computer"])
                sandbox = s
                sandboxId = s.sandboxID
                status = .working("Connecting…")
                try await waitForHealth()
                guard try await claim(secret) else { throw FriendlyError("Your build computer is locked to another phone.") }
            }
            try await openStorage(app)
            connectSocket(app)
            startHeartbeat(e2b)
            status = .ready
            await catchUp(app)
            Task { await app.nameOldApps() }
            buildHelpersInBackground()
            removeOldNameLeftoversOnce()
        } catch {
            let f = error as? FriendlyError
            let msg = f?.message ?? error.localizedDescription
            failureDetail = [msg, f?.detail ?? ""].filter { !$0.isEmpty }.joined(separator: "\n")
            status = .failed(msg)
        }
    }

    /// Opens rocket-data on the computer, wherever it is. The computer can still work from its own copy when GitHub
    /// won't let it in, but nothing it makes is saved there, so that's said once each time it starts.
    func openStorage(_ app: AppModel) async throws {
        owner = app
        let r = try await call("POST", "/data/open", app.storageForComputer)
        let before = storageProblem
        storageProblem = (r["problem"] as? String).map { StorageProblem(message: $0, denied: r["denied"] as? Bool == true) }
        guard let p = storageProblem, p != before, app.problem == nil else { return }
        app.problem = FriendlyError("Rocket's computer can't save to GitHub right now. It carries on with its own copy.", action: "OK", detail: p.message)
    }

    /// Connects to the Fly.io computer: wakes it, pairs (the computer checks the phone's GitHub sign-in with GitHub),
    /// brings it to this app's version, then opens the data repo and the live events.
    private func setUpSprite(_ app: AppModel, url: URL) async {
        guard let gh = app.token?.accessToken else { status = .failed("Sign in to GitHub first."); return }
        do {
            failureDetail = nil
            status = .working("Connecting to your computer…")
            await loadModels(app)
            try await waitForHealth()
            let secret = Self.workerSecret()
            var req = try request("POST", "/claim")
            req.setValue(secret, forHTTPHeaderField: "x-rocket-secret")
            req.setValue(gh, forHTTPHeaderField: "x-github-token")
            let r = try await URLSessionTransport().send(req)
            guard r.ok else {
                throw FriendlyError(r.status == 401 ? "Your computer belongs to another GitHub account. Sign in with \(app.user?.login ?? "the owner's account")." : "Your computer didn't let Rocket connect. Try again.",
                                    detail: "POST /claim → HTTP \(r.status) \(r.text.prefix(200))")
            }
            // The computer runs exactly the code this app was built from; it updates itself when they differ.
            if Self.commit.count == 40, let st = try? await call("GET", "/status"), (st["commit"] as? String) != Self.commit {
                status = .working("Updating your computer to this version of Rocket (about a minute)…")
                if (try? await call("POST", "/update", ["commit": Self.commit])) != nil {
                    try? await Task.sleep(for: .seconds(8))
                    for _ in 0..<75 {
                        if let s = try? await call("GET", "/status"), (s["commit"] as? String) == Self.commit { break }
                        try? await Task.sleep(for: .seconds(4))
                    }
                }
            }
            // A restart forgets nothing on the computer, but open each project again so it's surely current.
            app.openedProjects.removeAll()
            try await openStorage(app)
            connectSocket(app)
            status = .ready
            await catchUp(app)
            // Runs still going on the computer (started before the app was closed), then connectors and providers.
            await syncRunning(app)
            Task { await loadMachine(); await app.loadFly(); await CrashReports.shared.send(self); await app.nameOldApps() }
        } catch {
            let f = error as? FriendlyError
            let msg = f?.message ?? error.localizedDescription
            failureDetail = [msg, f?.detail ?? ""].filter { !$0.isEmpty }.joined(separator: "\n")
            status = .failed(msg)
        }
    }

    // MARK: Building Rocket's E2B templates from the phone

    static let builtKey = "bc.workerTemplateCommit"
    static let helpersKey = "bc.helperTemplatesCommit"

    /// The commit this app was built from (CI bakes it in); the build computer runs exactly this code.
    static var commit: String {
        let c = (Bundle.main.object(forInfoDictionaryKey: "RocketCommit") as? String ?? "").trimmingCharacters(in: .whitespaces)
        return c.isEmpty || c.hasPrefix("$(") ? "main" : c
    }

    private func ensureTemplate(_ e2b: E2BAPI, force: Bool) async throws {
        if !force, (try? await e2b.templateExists(name: Self.templateID)) == true { return }
        let first = "Setting up your build computer (once per Rocket update, usually under a minute)…"
        status = .working(first)
        try await e2b.buildTemplate(name: Self.templateID, cpuCount: 1, memoryMB: 1024,
                                    template: E2BTemplates.worker(ref: Self.commit)) { [weak self] line in
            let short = line.trimmingCharacters(in: .whitespacesAndNewlines).prefix(90)
            await MainActor.run { self?.status = .working("\(first)\n\(short)") }
        }
        UserDefaults.standard.set(Self.commit, forKey: Self.builtKey)
    }

    /// Preview and inspector computers are built quietly after the build computer is up,
    /// in the E2B project that runs them (the sandboxes key when you added one).
    private func buildHelpersInBackground() {
        guard UserDefaults.standard.string(forKey: Self.helpersKey) != Self.commit,
              let key = Keychain.get(.e2bSandboxesProjectKey) ?? Keychain.get(.e2bKeysProjectKey) else { return }
        let ref = Self.commit
        Task.detached {
            let e2b = E2BAPI(apiKey: key)
            do {
                try await e2b.buildTemplate(name: E2BTemplates.previewName, cpuCount: 2, memoryMB: 4096, template: E2BTemplates.preview(ref: ref)) { _ in }
                try await e2b.buildTemplate(name: E2BTemplates.inspectorName, cpuCount: 1, memoryMB: 1024, template: E2BTemplates.inspector()) { _ in }
                await MainActor.run { UserDefaults.standard.set(ref, forKey: Self.helpersKey) }
            } catch {
                // Retried on the next start; previews say so themselves if they can't start.
            }
        }
    }

    /// Once per install, quietly: remove what the app's old-name version left in E2B (see OldName),
    /// in both E2B projects. Tried again on the next start until nothing is left.
    private func removeOldNameLeftoversOnce() {
        let doneKey = "bc.oldNameLeftoversRemoved"
        guard !UserDefaults.standard.bool(forKey: doneKey) else { return }
        let keys = Array(Set([Keychain.get(.e2bKeysProjectKey), Keychain.get(.e2bSandboxesProjectKey)].compactMap { $0 }))
        guard !keys.isEmpty else { return }
        Task.detached {
            var clean = true
            for k in keys {
                let ok = await E2BAPI(apiKey: k).removeOldNameLeftovers()
                if !ok { clean = false }
            }
            if clean { await MainActor.run { UserDefaults.standard.set(true, forKey: doneKey) } }
        }
    }

    /// Refresh the locked GitHub token after the phone renews it (rule 42).
    func updateGitHubSecret(_ token: String) async {
        guard !onSprite, let key = Keychain.get(.e2bKeysProjectKey), sandboxId != nil else { return }
        let e2b = E2BAPI(apiKey: key)
        try? await e2b.putSecret(SecretName.githubBasic, value: Data("x-access-token:\(token)".utf8).base64EncodedString())
    }

    func pause() async {
        // The Fly.io computer sleeps by itself when nothing uses it.
        if onSprite { socket?.cancel(); status = .notSetUp; return }
        guard let key = Keychain.get(.e2bKeysProjectKey), let id = sandboxId else { return }
        heartbeat?.cancel()
        socket?.cancel()
        try? await E2BAPI(apiKey: key).pause(id)
        status = .notSetUp
    }

    func loadModels(_ app: AppModel) async {
        guard let key = Keychain.get(.oneproviderKey) else { return }
        modelsProblem = nil
        let list: [ProviderModel]
        do { list = try await ModelCatalog(baseURL: "https://api.oneprovider.dev/v1", key: key).fetch() }
        catch let f as FriendlyError { modelsProblem = f.message; return }
        catch { modelsProblem = "OneProvider didn't answer just now."; return }
        guard !list.isEmpty else { modelsProblem = "OneProvider sent back no models."; return }
        do {
            var applied = list
            for i in applied.indices where app.settings.planOnlyModels.contains(applied[i].id) {
                applied[i].supportsTools = false
            }
            oneProviderModels = applied
            models = applied + flyModels
            let builderGone = app.settings.builderModel.map { id in applied.first { $0.id == id }?.supportsTools == false } ?? false
            // One model does everything, the one the owner picked (no hidden helper model for small jobs).
            if app.settings.builderModel == nil || builderGone {
                let b = ModelPick.builder(from: applied)?.id
                await app.updateSettings("rocket: pick models") { s in s.builderModel = b }
            }
        }
    }

    private static func workerSecret() -> String {
        if let s = Keychain.get(.workerSecret) { return s }
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        let s = Data(bytes).base64EncodedString()
        Keychain.set(s, for: .workerSecret)
        return s
    }

    // MARK: Talking to it

    private var baseURL: URL? { Self.machineURL ?? sandbox?.url(port: 8080) }

    private func request(_ method: String, _ path: String, _ body: Any? = nil) throws -> URLRequest {
        guard let base = baseURL, let url = URL(string: base.absoluteString + path) else { throw FriendlyError("Your build computer isn't connected.") }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = 60
        if let t = sandbox?.trafficAccessToken { req.setValue(t, forHTTPHeaderField: "e2b-traffic-access-token") }
        req.setValue(Keychain.get(.workerSecret), forHTTPHeaderField: "x-rocket-secret")
        if var body {
            // Every request says which language the owner reads, so the AI never answers in another one.
            if var dict = body as? [String: Any], dict["ownerLanguage"] == nil {
                dict["ownerLanguage"] = Self.ownerLanguage
                body = dict
            }
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            // Big attachments: a minute per 10 MB on top.
            if let n = req.httpBody?.count, n > 2_000_000 { req.timeoutInterval = 60 + Double(n / 10_000_000 + 1) * 60 }
        }
        return req
    }

    /// "Searching the web for …" or "Reading example.com" for a web request in the chat's steps.
    static func webLine(_ raw: String?) -> String {
        guard let raw, let u = URLComponents(string: raw), let host = u.host else { return "Looking it up on the web" }
        if host.hasSuffix("duckduckgo.com"), let q = u.queryItems?.first(where: { $0.name == "q" })?.value, !q.isEmpty {
            return "Searching the web for “\(q.prefix(60))”"
        }
        return "Reading \(host.replacingOccurrences(of: "www.", with: ""))"
    }

    /// The iPhone's first language, named in English ("English", "Spanish"), for the AI's replies.
    static var ownerLanguage: String {
        let code = Locale.preferredLanguages.first.map { Locale(identifier: $0).language.languageCode?.identifier ?? "en" } ?? "en"
        return Locale(identifier: "en").localizedString(forLanguageCode: code) ?? "English"
    }

    /// The worker asks for one preview host to be allowed out before it can reach the preview (rule 2).
    struct NeedsNetwork: Error { var host: String }

    var previewHosts: [String] {
        get { UserDefaults.standard.stringArray(forKey: "bc.previewHosts") ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: "bc.previewHosts") }
    }

    /// The integrations in use (no keys in here: those are E2B Secrets), kept so a fresh build computer starts with them.
    var integrations: IntegrationsFile {
        get { UserDefaults.standard.data(forKey: "bc.integrations").flatMap { try? JSONCoding.decoder.decode(IntegrationsFile.self, from: $0) } ?? IntegrationsFile() }
        set { UserDefaults.standard.set(try? JSONCoding.encoder.encode(newValue), forKey: "bc.integrations") }
    }

    /// Extra AI connections (names and addresses only); each key rides as an E2B Secret for its own host.
    var aiConnections: [AIConnection] {
        get { UserDefaults.standard.data(forKey: "bc.aiConnections").flatMap { try? JSONCoding.decoder.decode([AIConnection].self, from: $0) } ?? [] }
        set { UserDefaults.standard.set(try? JSONCoding.encoder.encode(newValue), forKey: "bc.aiConnections") }
    }

    var network: BuildComputerNetwork {
        let i = integrations
        return BuildComputerNetwork(integrationHosts: i.liveOpenHosts, integrationSecrets: i.liveSecrets + aiConnections.compactMap(\.egress),
                                    previewHosts: previewHosts)
    }

    /// Re-sends the internet rules (after an AI connection is added or removed).
    func applyNetwork() async throws {
        guard !onSprite, let key = Keychain.get(.e2bKeysProjectKey), let id = sandboxId else { return }
        try await E2BAPI(apiKey: key).updateNetwork(id, network)
    }

    /// New integration hosts take effect on the running build computer straight away.
    func applyIntegrations(_ file: IntegrationsFile) async throws {
        integrations = file
        guard !onSprite, let key = Keychain.get(.e2bKeysProjectKey), let id = sandboxId else { return }
        try await E2BAPI(apiKey: key).updateNetwork(id, network)
    }

    /// Adds exactly this host (never a wildcard) and replaces the build computer's internet rules.
    func allowPreviewHost(_ host: String) async throws {
        if onSprite { return }
        let h = host.lowercased()
        // Only a preview computer's own address (port-sandbox.e2b.app), never a wildcard or another site.
        guard h.range(of: #"^[0-9]{2,5}-[a-z0-9]{6,64}\.e2b\.(app|dev)$"#, options: .regularExpression) != nil else { throw FriendlyError("That preview address doesn't look right.") }
        guard let key = Keychain.get(.e2bKeysProjectKey), let id = sandboxId else { throw FriendlyError("Your build computer isn't connected.") }
        if !previewHosts.contains(h) { previewHosts = Array((previewHosts + [h]).suffix(20)) }
        try await E2BAPI(apiKey: key).updateNetwork(id, network)
    }

    /// Downloads a file kept on Rocket's computer (a file sent in the chat, a Canvas file) to a temporary file named `name`.
    func download(_ path: String, name: String) async throws -> URL {
        if status != .ready { throw FriendlyError("Rocket's computer isn't connected yet. Try again in a moment.") }
        var req = try request("GET", path)
        req.timeoutInterval = 600
        let (tmp, resp) = try await URLSession.shared.download(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw FriendlyError(code == 404 ? "That file isn't on Rocket's computer any more." : "The download didn't work (\(code)). Try again.") }
        let dir = FileManager.default.temporaryDirectory.appending(path: "rocket-files/\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appending(path: name.replacingOccurrences(of: "/", with: "-"))
        try FileManager.default.moveItem(at: tmp, to: url)
        return url
    }

    @discardableResult
    func call(_ method: String, _ path: String, _ body: Any? = nil) async throws -> [String: Any] {
        // Opening repos is safe to repeat, so a passing network blip gets two more tries. The Fly.io computer can
        // answer "not answering" (a web page, not Rocket) for a moment while it wakes: that never reached Rocket.
        let retries = (path == "/data/open" || path == "/projects/open") ? 2 : (onSprite ? 3 : 0)
        var attempt = 0
        var reopened = false
        while true {
            let r = try await URLSessionTransport().send(try request(method, path, body))
            let obj = (try? JSONSerialization.jsonObject(with: r.body)) as? [String: Any] ?? [:]
            if r.status == 409, let host = obj["needsNetwork"] as? String { throw NeedsNetwork(host: host) }
            if r.ok { return obj }
            // The computer started again without its storage: open it, then ask once more.
            if r.status == 409, obj["needsStorage"] as? Bool == true, !reopened, let owner {
                reopened = true
                try await openStorage(owner)
                continue
            }
            let wakingUp = onSprite && [502, 503].contains(r.status) && obj.isEmpty
            if attempt < retries, wakingUp || ((path == "/data/open" || path == "/projects/open") && [500, 502, 503, 504].contains(r.status)) {
                attempt += 1
                try await Task.sleep(for: .seconds(Double(attempt) * 2))
                continue
            }
            let why = (obj["detail"] as? String).map { "\($0)\n" } ?? (obj.isEmpty ? "\(r.text.prefix(300))\n" : "")
            throw FriendlyError((obj["error"] as? String) ?? "Something went wrong. Try again.",
                                detail: "\(why)\(method) \(path) → HTTP \(r.status)")
        }
    }

    /// The template's worker starts before any phone exists; the phone hands it the connection
    /// secret once. Only the phone can reach the sandbox (E2B traffic token), so the first claim is ours.
    private func claim(_ secret: String) async throws -> Bool {
        var req = try request("POST", "/claim")
        req.setValue(secret, forHTTPHeaderField: "x-rocket-secret")
        let r = try await URLSessionTransport().send(req)
        return r.ok
    }

    private func waitForHealth() async throws {
        for _ in 0..<30 {
            if let req = try? request("GET", "/health"), let r = try? await URLSessionTransport().send(req), r.ok { return }
            try await Task.sleep(for: .seconds(2))
        }
        throw FriendlyError("Your build computer started but isn't answering.")
    }

    /// While busy, keep the sandbox alive: URL traffic alone doesn't extend E2B's timeout (rule 2).
    private func startHeartbeat(_ e2b: E2BAPI) {
        heartbeat?.cancel()
        if onSprite { return }
        heartbeat = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                guard let self, let id = self.sandboxId, !self.runningJob.isEmpty else { continue }
                _ = try? await e2b.connect(id, timeout: 600)
            }
        }
    }

    private func connectSocket(_ app: AppModel) {
        guard var req = try? request("GET", "/events") else { return }
        req.url = URL(string: req.url!.absoluteString.replacingOccurrences(of: "https://", with: "wss://"))
        socket?.cancel(with: .goingAway, reason: nil)
        let task = URLSession.shared.webSocketTask(with: req)
        // A long run's end carries all its steps: more than the 1 MB a socket takes by default.
        task.maximumMessageSize = 64 * 1024 * 1024
        socket = task
        task.resume()
        receive(task, app)
        startPing(task, app)
    }

    @ObservationIgnored private var pinger: Task<Void, Never>?

    /// A connection can die without a word while the app is in the background (iOS suspends it), and then nothing new
    /// arrives while the job carries on (19 Dec: the chat sat still for 30 minutes while the AI kept working). A ping
    /// every 15 seconds finds that out; a missed pong reconnects and catches up.
    private func startPing(_ task: URLSessionWebSocketTask, _ app: AppModel) {
        pinger?.cancel()
        pinger = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(15))
                guard let self, !Task.isCancelled, self.socket === task, self.status == .ready else { return }
                // Whichever comes first, the pong or 10 seconds, answers (never both, never neither).
                let alive = await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
                    let once = Once()
                    task.sendPing { err in if once.take() { c.resume(returning: err == nil) } }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 10) { if once.take() { c.resume(returning: false) } }
                }
                if !alive, self.socket === task { await self.refreshLive(app); return }
            }
        }
    }

    /// Back in the app (or the connection dropped): a fresh connection, and every running job's steps read back, so the
    /// chat shows everything that happened while it wasn't looking.
    func refreshLive(_ app: AppModel) async {
        guard status == .ready else { return }
        connectSocket(app)
        await catchUp(app)
    }

    private func receive(_ task: URLSessionWebSocketTask, _ app: AppModel) {
        task.receive { [weak self] result in
            Task { @MainActor in
                guard let self else { return }
                switch result {
                case .success(.string(let s)):
                    self.handle(s, app)
                    self.receive(task, app)
                case .success:
                    self.receive(task, app)
                case .failure:
                    // Reconnect after a short wait; jobs keep running on the build computer. (A connection this phone
                    // already replaced is left alone.)
                    guard self.socket === task else { return }
                    try? await Task.sleep(for: .seconds(3))
                    if self.status == .ready, self.socket === task {
                        self.connectSocket(app)
                        await self.catchUp(app)
                    }
                }
            }
        }
    }

    /// When each job started working, for "Working for 36s".
    var jobStarted: [String: Date] = [:] {
        didSet { UserDefaults.standard.set(jobStarted.mapValues(\.timeIntervalSince1970), forKey: "bc.jobStarted") }
    }

    /// The runs that were going when the app last closed.
    func restoreRunning() {
        let jobs = UserDefaults.standard.dictionary(forKey: "bc.runningJob") as? [String: String] ?? [:]
        let started = (UserDefaults.standard.dictionary(forKey: "bc.jobStarted") as? [String: Double] ?? [:]).mapValues { Date(timeIntervalSince1970: $0) }
        jobStarted = started.filter { jobs.values.contains($0.key) }
        // Lock Screen cards of runs that aren't going any more would stay on "Building" for hours.
        live.endLeftovers(except: Set(jobs.keys))
        runningJob = jobs
    }

    /// The app was deleted: its run no longer shows, now or after a relaunch.
    func forgetRun(_ slug: String) {
        guard let job = runningJob[slug] else { return }
        runningJob[slug] = nil; jobStarted[job] = nil; events[slug] = nil; jobTools[job] = nil; buildJobs.remove(job)
        live.finish(job: job, ok: false, line: "Stopped")
    }

    /// Signed out or wiped: nothing about past runs stays on the phone.
    func forgetRunning() {
        runningJob = [:]; jobStarted = [:]; events = [:]; jobTools = [:]; buildJobs = []
        live.endLeftovers(except: [])
    }

    /// What Rocket's computer is working on right now, so a run started before the app was closed shows again.
    func syncRunning(_ app: AppModel) async {
        guard isReady, let r = try? await call("GET", "/jobs") else { return }
        for run in LiveRun.list(r["jobs"]) where runningJob[run.slug] == nil && !endedJobs.contains(run.id) {
            if let at = run.startedAt { jobStarted[run.id] = at }
            if let thread = run.threadId { app.jobThreads[run.id] = thread }
            track(run.id, for: run.slug, building: run.building)
        }
        await catchUp(app)
    }

    /// Marks a job as this project's running one, unless it already ended (a quick job's end can arrive before its start reply).
    func track(_ job: String, for slug: String, building: Bool = false) {
        guard !endedJobs.contains(job) else { return }
        if building { buildJobs.insert(job) }
        if jobStarted[job] == nil { jobStarted[job] = Date() }
        runningJob[slug] = job
    }

    /// Ends sent while the connection was down (the phone asleep, a network change) are read back from the job itself,
    /// so a finished run never leaves the chat on "Building…".
    func catchUp(_ app: AppModel) async {
        guard isReady else { return }
        for (slug, job) in runningJob {
            let r: [String: Any]
            do { r = try await call("GET", "/jobs/\(job)") }
            catch let f as FriendlyError where f.detail.contains("HTTP 404") {
                // The computer restarted (an update) and forgot the run: its reply, if any, is in the saved chat.
                let chat = app.jobThreads[job] ?? app.chatKey(slug)
                let read = await app.loadThread(slug, chat: chat)
                guard runningJob[slug] == job else { continue }
                if read, app.threads[chat]?.last?.role == .owner {
                    // It never answered: say so (with Try again) instead of going quiet.
                    let end: [String: Any] = ["slug": slug, "jobId": job, "threadId": chat, "type": "failed",
                                              "message": "Rocket's computer restarted before this was finished. Try again to carry on."]
                    if let d = try? JSONSerialization.data(withJSONObject: end) { handle(String(decoding: d, as: UTF8.self), app) }
                } else {
                    runningJob[slug] = nil
                    jobStarted[job] = nil
                    buildJobs.remove(job)
                    app.jobThreads[job] = nil
                    events[slug]?.removeAll { $0.jobId == job }
                    live.finish(job: job, ok: true, line: "Finished")
                }
                continue
            } catch { continue }
            let status = r["status"] as? String ?? ""
            // Still working: show every step it took while the phone wasn't listening.
            if !["done", "failed", "stopped"].contains(status) {
                guard runningJob[slug] == job else { continue }
                if let steps = ChatStep.list(r["steps"]) { replaceLiveSteps(slug: slug, job: job, steps: steps) }
                // A question asked while the app was closed gets its Approve card back.
                if case .waiting(let rid, let hash, let action, _) = CheckIn.read(r),
                   !(events[slug] ?? []).contains(where: { $0.type == "needs_answer" && $0.requestId == rid }) {
                    var ev = WorkerEvent(type: "needs_answer", text: "Wants to \(action)", jobId: job)
                    ev.requestId = rid
                    ev.actionHash = hash
                    events[slug, default: []].append(ev)
                    live.update(job: job, line: ev.text, needsYou: true)
                }
                continue
            }
            guard runningJob[slug] == job else { continue }
            var obj = r
            obj["slug"] = slug
            obj["jobId"] = job
            obj["type"] = status == "done" ? "done" : "failed"
            if status == "done" { obj["status"] = r["result"] } else { obj["message"] = r["error"] as? String ?? "That didn't work." }
            if let d = try? JSONSerialization.data(withJSONObject: obj), let s = String(data: d, encoding: .utf8) { handle(s, app) }
        }
    }

    /// The live list for a running job, rebuilt from the job's own step record (questions waiting for you stay).
    private func replaceLiveSteps(slug: String, job: String, steps: [ChatStep]) {
        var list = events[slug, default: []]
        let kept = list.filter { $0.jobId == job && $0.type != "progress" }
        list.removeAll { $0.jobId == job }
        jobTools[job] = steps.compactMap { $0.kind == "tool" ? $0.name : nil }
        for st in steps {
            var ev = WorkerEvent(type: "progress", text: "", jobId: job)
            ev.kind = st.kind
            switch st.kind {
            case "tool":
                let tool = st.name ?? ""
                ev.tool = tool; ev.ok = st.ok ?? true; ev.target = st.target; ev.input = st.input; ev.output = st.output
                ev.text = RunOutcome.stepLabel(tool: tool, ok: ev.ok)
            default:
                ev.text = st.text ?? ""
            }
            if ev.kind == "tool" || !ev.text.isEmpty { list.append(ev) }
        }
        list.append(contentsOf: kept)
        if list.count > 400 { list.removeFirst(list.count - 400) }
        events[slug] = list
    }

    private func handle(_ s: String, _ app: AppModel) {
        guard let obj = (try? JSONSerialization.jsonObject(with: Data(s.utf8))) as? [String: Any],
              let slug = obj["slug"] as? String, let jobId = obj["jobId"] as? String, let type = obj["type"] as? String else { return }
        if type == "done" || type == "failed" {
            guard !endedJobs.contains(jobId) else { return }
            endedJobs.insert(jobId)
        }
        // Jobs that belong to no project (watched-page notes): refresh their screen, no chat line.
        if slug.hasPrefix("_") {
            if type == "done" || type == "failed" { Task { await app.loadIntelligence() } }
            return
        }
        var ev = WorkerEvent(type: type, text: "", jobId: jobId)
        switch type {
        case "progress":
            let e = obj["event"] as? [String: Any] ?? [:]
            switch e["type"] as? String {
            case "tool":
                let tool = e["name"] as? String ?? ""
                ev.tool = tool
                ev.kind = "tool"
                ev.ok = (e["ok"] as? Bool) ?? true
                ev.target = e["target"] as? String
                ev.input = e["input"] as? String
                ev.output = e["output"] as? String
                jobTools[jobId, default: []].append(tool)
                ev.text = RunOutcome.stepLabel(tool: tool, ok: ev.ok, detail: e["detail"] as? String ?? "")
            case "thinking.delta":
                // The AI is thinking right now: its words go into the live thought as they arrive.
                let piece = e["text"] as? String ?? ""
                guard !piece.isEmpty else { return }
                var list = events[slug, default: []]
                if let i = list.lastIndex(where: { $0.jobId == jobId }), list[i].kind == "thought", list[i].streaming {
                    list[i].text += piece
                } else {
                    ev.kind = "thought"; ev.text = piece; ev.streaming = true
                    list.append(ev)
                    // The Lock Screen hears once per thought, not once per word.
                    live.update(job: jobId, line: "Thinking", needsYou: false)
                }
                events[slug] = list
                return
            case "thinking":
                ev.kind = "thought"
                ev.text = e["text"] as? String ?? ""
                guard !ev.text.isEmpty else { return }
                // The step ended: its whole thought replaces what streamed in.
                if var list = events[slug], let i = list.lastIndex(where: { $0.jobId == jobId }), list[i].kind == "thought", list[i].streaming {
                    list[i].text = ev.text
                    list[i].streaming = false
                    events[slug] = list
                    return
                }
            case "compacted": ev.kind = "note"; ev.text = "Earlier messages summed up"
            case "steered": ev.kind = "note"; ev.text = "Got your note: \((e["text"] as? String ?? "").prefix(80))"
            case "text":
                // The reply itself arrives with "done"; only the lines written between steps go in the list.
                if e["final"] as? Bool == true { return }
                ev.kind = "note"
                ev.text = e["text"] as? String ?? ""
            default: return
            }
        case "needs_answer":
            let a = obj["action"] as? [String: Any] ?? [:]
            let input = a["input"] as? [String: Any] ?? [:]
            ev.text = "Wants to \((a["name"] as? String ?? "").replacingOccurrences(of: "_", with: " ")) \(input["path"] as? String ?? input["command"] as? String ?? "")"
            ev.requestId = obj["requestId"] as? String
            ev.actionHash = obj["actionHash"] as? String
            if let r = ev.requestId, let h = ev.actionHash {
                let name = (a["name"] as? String ?? "make a change").replacingOccurrences(of: "_", with: " ")
                app.askIfAway(slug: slug, requestId: r, actionHash: h, action: name, deletesData: Self.deletesData(a))
            }
        case "done":
            if runningJob[slug] == jobId { runningJob[slug] = nil }
            buildJobs.remove(jobId)
            ev.text = (obj["message"] as? String) ?? (obj["text"] as? String ?? "Done.")
            ev.commitSha = obj["commitSha"] as? String
            ev.costUsd = obj["costUsd"] as? Double
            ev.threadId = obj["threadId"] as? String
            ev.replyId = obj["replyId"] as? String
            ev.contextTokens = obj["contextTokens"] as? Int
            // "split" when the end is read back from the job after the phone was asleep.
            ev.contextSplit = ((obj["contextSplit"] ?? obj["split"]) as? [String: Any])?.compactMapValues { ($0 as? Int) ?? ($0 as? Double).map { Int($0) } }
            ev.plan = obj["plan"] as? Bool ?? false
            ev.appChanged = obj["appChanged"] as? Bool ?? true
            ev.status = obj["status"] as? String
            ev.roadmapFinished = obj["roadmapFinished"] as? Bool ?? false
            worked(&ev, obj)
            app.recordRunTools(job: jobId, tools: jobTools.removeValue(forKey: jobId) ?? [])
            app.finishChat(slug: slug, event: ev)
            app.notifyIfAway(slug: slug, job: jobId, done: true, text: ev.text)
        case "step":
            let n = obj["n"] as? Int
            let task = obj["task"] as? String ?? "a step"
            let left = obj["remaining"] as? Int
            ev.text = "Step \(n.map(String.init) ?? ""): \(task)\(left.map { " · \($0) left" } ?? "")"
        case "failed":
            if runningJob[slug] == jobId { runningJob[slug] = nil }
            buildJobs.remove(jobId)
            ev.text = obj["message"] as? String ?? "That didn't work."
            worked(&ev, obj)
            app.finishChat(slug: slug, event: ev)
            app.notifyIfAway(slug: slug, job: jobId, done: false, text: ev.text)
        case "context":
            if let n = obj["tokens"] as? Int { app.recordContext((obj["threadId"] as? String) ?? app.chatKey(slug), slug: slug, tokens: n) }
            return
        case "started":
            // It was waiting behind another change; the clock starts now.
            jobStarted[jobId] = Date()
            return
        case "phone_request":
            guard let r = PhoneRequest(obj) else { return }
            ev.text = r.tool == "canvas_file_get" ? "Reading a Canvas file" : r.tool == "canvas_file_put" ? "Adding a file to the Canvas"
                : r.tool == "preview_network" ? "Starting the project's computer"
                : r.tool == "github_repos" ? "Looking through your GitHub repositories"
                : r.tool == "web_fetch" ? Self.webLine(r.input["url"])
                : "Asking your iPhone (\(r.tool.replacingOccurrences(of: "phone_", with: "").replacingOccurrences(of: "_", with: " ")))"
            app.phoneRequested(r)
        default: return
        }
        switch type {
        case "done", "failed":
            live.finish(job: jobId, ok: type == "done", line: ev.text)
            // The live lines were only for the working card; a finished job's lines go, so the list never grows without end.
            events[slug]?.removeAll { $0.jobId == jobId }
            jobStarted[jobId] = nil
            return
        default:
            // The Lock Screen gets a short line, never a whole thought.
            live.update(job: jobId, line: ev.kind == "thought" ? "Thinking" : ev.text, needsYou: type == "needs_answer")
        }
        var list = events[slug, default: []]
        if type == "needs_answer", let r = ev.requestId, list.contains(where: { $0.type == "needs_answer" && $0.requestId == r }) { return }
        list.append(ev)
        if list.count > 400 { list.removeFirst(list.count - 400) }
        events[slug] = list
    }

    /// The finished run's steps and time, for the reply's "Worked for" line (the phone's own clock when the build computer sent none).
    private func worked(_ ev: inout WorkerEvent, _ obj: [String: Any]) {
        ev.steps = ChatStep.list(obj["steps"])
        ev.files = ChatFile.list(obj["files"])
        ev.workedMs = (obj["workedMs"] as? Int) ?? jobStarted[ev.jobId].map { Int(Date().timeIntervalSince($0) * 1000) }
    }

    /// The build computer's own rule for "deleting data can only be approved inside the app".
    static func deletesData(_ action: [String: Any]) -> Bool {
        let name = action["name"] as? String ?? ""
        let sql = (action["input"] as? [String: Any])?["sql"] as? String ?? ""
        return name.range(of: "delete|remove|drop", options: [.regularExpression, .caseInsensitive]) != nil
            || (name == "write_migration" && sql.range(of: "\\b(drop|truncate|delete)\\b", options: [.regularExpression, .caseInsensitive]) != nil)
    }

    func answer(_ ev: WorkerEvent, approve: Bool) async {
        guard let rid = ev.requestId else { return }
        // The card goes away as soon as it's answered.
        for slug in events.keys { events[slug]?.removeAll { $0.type == "needs_answer" && $0.requestId == rid } }
        _ = try? await call("POST", "/approvals/\(rid)", ["approve": approve, "actionHash": ev.actionHash ?? "", "fromLockScreen": false])
    }
}
