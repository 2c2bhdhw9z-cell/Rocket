import SwiftUI
import UserNotifications
import RocketCore

/// The pages inside Settings.
enum SettingsRoute: Hashable { case model, aiProviders, appearance, github, storage, buildComputer, connectors, skills, phone, supabase, allowances, backup }

/// Settings: you, then short groups of rows that each open their own page, then Sign out.
struct SettingsSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.dismiss) private var dismiss
    @State private var path: [SettingsRoute] = Self.firstRoute
    @State private var confirmSignOut = false
    @State private var showLeftovers = false
    @State private var showFuel = false
    @State private var showWipe = LaunchOptions.screen == "settings-delete-all"
    @State private var notifications: String?

    static var firstRoute: [SettingsRoute] {
        switch LaunchOptions.screen {
        case "settings-allowances": return [.allowances]
        case "settings-keys", "settings-ai-service": return [.model, .aiProviders]
        case "settings-appearance": return [.appearance]
        case "settings-github", "settings-sign-in-ended": return [.github]
        case "settings-storage": return [.storage]
        case "settings-skills", "integrations-add-skill", "integrations-skill-search": return [.skills]
        case "settings-phone": return [.phone]
        case "settings-computer": return [.buildComputer]
        default: return []
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            list
                .pageHeader("Settings")
                .background(Color.sheet)
                .navigationDestination(for: SettingsRoute.self) { r in
                    page(r).background(Color.sheet)
                }
        }
        .tkSheet()
        .presentationDetents([.large])
        .task { await model.loadIntegrations() }
        .task { if model.flyCatalog == nil { await model.loadFly() } }
        .task {
            let s = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
            notifications = model.demo || s == .authorized || s == .provisional ? "On" : "Off"
        }
        .sheet(isPresented: $showWipe) { DeleteAllSheet() }
        .sheet(isPresented: $showLeftovers) { LeftoversSheet() }
        .shortSheet(isPresented: $showFuel) { FuelSheet() }
        .alert("Sign out of GitHub on this phone?", isPresented: $confirmSignOut) {
            Button("Sign out", role: .destructive) { dismiss(); model.signOut() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(BuildComputer.machineURLSet ? "Your projects stay in your GitHub account and on Rocket's computer. Your OneProvider key stays on this iPhone." : "Your projects stay in your GitHub account. Your AI and E2B keys stay on this iPhone.")
        }
    }

    @ViewBuilder private func page(_ r: SettingsRoute) -> some View {
        switch r {
        case .model: ModelSheet(slug: nil, inSettings: true)
        case .aiProviders: AIProvidersPage()
        case .appearance: AppearancePage()
        case .github: GitHubPage()
        case .storage: StoragePage()
        case .buildComputer: BuildComputerPage()
        case .connectors: IntegrationsView()
        case .skills: SkillsPage()
        case .phone: PhonePage()
        case .supabase: SupabasePage()
        case .allowances: AllowancesPage()
        case .backup: BackupPage()
        }
    }

    private var list: some View {
        RKForm {
            account
            RKGroup {
                Button { showFuel = true } label: {
                    RKRow(icon: "fuel", title: "Fuel", value: model.prepaidFuel.lastSeen.map { "\(FuelReading.money($0)) left" }, valueColor: model.fuelLow ? .need : nil)
                }
                RKDivider()
                link(.model) { RKRow(icon: "model", title: "AI model", value: keyMissing ? "Needs a key" : modelName, valueColor: keyMissing ? .need : nil) }
                RKDivider()
                link(.connectors) { RKRow(icon: "plug", title: "Connectors", value: connectors) }.accessibilityIdentifier("connectorsRow")
                RKDivider()
                link(.skills) { RKRow(icon: "skill", title: "Skills", value: model.skills.isEmpty ? nil : "\(model.skills.count)") }.accessibilityIdentifier("skillsRow")
            }
            RKGroup {
                link(.appearance) { RKRow(icon: "theme", title: "Appearance", value: AppearancePage.name(appearance.theme)) }
                RKDivider()
                Button { if let u = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(u) } } label: {
                    RKRow(icon: "bell", title: "Notifications", value: notifications, accessory: .external)
                }
                RKDivider()
                link(.phone) { RKRow(icon: "phone", title: "On this iPhone", value: PhoneGroup.on.isEmpty ? "Off" : "\(PhoneGroup.on.count) on") }.accessibilityIdentifier("phoneRow")
            }
            RKGroup {
                link(.github) { RKRow(icon: "key", title: "GitHub", value: model.signInEnded ? "Sign-in ended" : model.user == nil ? nil : "Signed in", valueColor: model.signInEnded ? .need : nil) }
                RKDivider()
                link(.storage) { RKRow(icon: "storage", title: "Storage", value: model.storageOwner) }
                RKDivider()
                link(.buildComputer) { RKRow(icon: "computer", title: "Build computer", value: buildStatus.0, valueColor: buildStatus.1) }.accessibilityIdentifier("buildComputerRow")
                RKDivider()
                link(.backup) { RKRow(icon: "save", title: "Backup", value: backup) }
                // Supabase is a connector now (Connectors › Supabase); its old page only shows for a key saved before.
                if Keychain.has(.supabaseToken) {
                    RKDivider()
                    link(.supabase) { RKRow(icon: "storage", title: "Supabase", value: model.supabaseProject != nil ? "rocket-apps" : "Connected") }.accessibilityIdentifier("supabaseTile")
                }
                // Only when you've let a connector act without asking for 24 hours, so you can take that back.
                if grants > 0 {
                    RKDivider()
                    link(.allowances) { RKRow(icon: "shield", title: "Allowed for 24 hours", value: "\(grants)") }
                }
            }
            RKGroup {
                Button { showLeftovers = true } label: { RKRow(icon: "trash", title: "Old deleted apps") }.accessibilityIdentifier("oldDeletedApps")
            }
            VStack(spacing: 2) {
                Button("Sign out") { confirmSignOut = true }.buttonStyle(SecondaryButtonStyle()).disabled(model.user == nil)
                Button("Delete all my data") { showWipe = true }.buttonStyle(TextButtonStyle(tint: .bad)).accessibilityIdentifier("deleteAll")
                Text("Rocket \(Self.info("CFBundleShortVersionString")) (\(Self.info("CFBundleVersion")))").tkFont(13).foregroundStyle(Color.faint)
            }
            .padding(.top, 8)
        }
        .buttonStyle(.plain)
    }

    private func link<V: View>(_ r: SettingsRoute, @ViewBuilder _ label: () -> V) -> some View { NavigationLink(value: r, label: label) }

    /// You. When the GitHub sign-in has ended, the way back in is right here.
    private var account: some View {
        HStack(spacing: 14) {
            NavigationLink(value: SettingsRoute.github) {
                HStack(spacing: 14) {
                    AvatarImage(user: model.user, size: 52)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(model.user?.name ?? model.user?.login ?? "Not signed in").tkFont(17, weight: .semibold).foregroundStyle(Color.ink).lineLimit(1)
                        Text(model.signInEnded ? "Sign-in ended" : model.user == nil ? "Sign in to keep your apps" : "Signed in with GitHub")
                            .tkFont(15).foregroundStyle(model.signInEnded ? Color.need : Color.soft).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
            }
            if model.signInEnded {
                Button("Sign in again") { dismiss(); model.signInAgain() }.buttonStyle(PillButtonStyle(prominent: true)).accessibilityIdentifier("signInAgain")
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .cardSurface()
    }

    // MARK: What each row says

    private static func info(_ k: String) -> String { Bundle.main.object(forInfoDictionaryKey: k) as? String ?? "?" }

    private var keyMissing: Bool { !model.demo && !Keychain.has(.oneproviderKey) }
    private var modelName: String? { model.settings.builderModel.map { ModelName.pretty(Thinking.base($0)) } }

    private var connectors: String? {
        let n = (model.flyCatalog?.yourServices.count ?? 0) + model.integrations.items.count
        return n > 0 ? "\(n)" : nil
    }

    private var grants: Int { model.integrations.items.reduce(0) { $0 + $1.allowed.filter { $0.until > Date() }.count } }

    private var backup: String {
        guard let d = model.lastWeeklyBackup else { return "None yet" }
        return Calendar.current.isDateInToday(d) ? "Today" : d.formatted(.dateTime.day().month(.abbreviated))
    }

    private var buildStatus: (String, Color?) {
        switch model.buildComputer.status {
        case .ready: return ("Ready", nil)
        case .working: return ("Getting ready", nil)
        case .failed: return ("Didn't start", .need)
        case .notSetUp: return ("Asleep", nil)
        }
    }
}

/// Dark, light or the same as the iPhone, and the one color in the app.
struct AppearancePage: View {
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance

    static func name(_ t: ThemeChoice) -> String {
        switch t {
        case .dark: return "Dark"
        case .light, .softMatcha, .warmPaper: return "Light"
        case .system: return "Same as iPhone"
        }
    }

    var body: some View {
        @Bindable var look = appearance
        RKForm {
            RKSection {
                RKChoices(options: [ThemeChoice.dark, .light, .system].map { ($0, Self.name($0)) },
                          selection: Binding(get: { appearance.scheme == .light ? .light : appearance.theme }, set: { model.setTheme($0) }))
            }
            RKSection {
                HStack(spacing: 10) {
                    ForEach(Accent.allCases) { a in
                        let on = a == appearance.accent
                        Button { withAnimation(.snappy) { look.accent = a } } label: {
                            VStack(spacing: 8) {
                                Circle().fill(a.bubble).frame(width: 46, height: 46)
                                    .overlay(Circle().fill(a.color).frame(width: 18, height: 18))
                                    .overlay(Circle().inset(by: -4).stroke(Color.ink, lineWidth: on ? 2 : 0))
                                Text(a.name).tkFont(15, weight: on ? .semibold : .regular)
                            }
                            .frame(maxWidth: .infinity).padding(.vertical, 8)
                        }
                        .accessibilityLabel("\(a.name), \(a.about)")
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            } header: { Text("Color") } footer: { Text("Your messages and small highlights.") }
        }
        .pageHeader("Appearance", leading: .back)
    }
}

/// Your GitHub account: who you're signed in as and how many repositories Rocket sees.
struct GitHubPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @State private var details = false

    var body: some View {
        RKForm {
            HStack(spacing: 14) {
                AvatarImage(user: model.user, size: 52)
                VStack(alignment: .leading, spacing: 1) {
                    Text(model.user?.name ?? model.user?.login ?? "Not signed in").tkFont(17, weight: .semibold).foregroundStyle(Color.ink)
                    Text(model.signInEnded ? "Sign-in ended" : model.user.map { "Signed in as \($0.login)" } ?? "Not signed in")
                        .tkFont(15).foregroundStyle(model.signInEnded ? Color.need : Color.soft)
                }
            }
            .card()
            .accessibilityElement(children: .combine)
            if model.signInEnded {
                Button("Sign in again") { model.signInAgain() }.buttonStyle(AccentButtonStyle()).accessibilityIdentifier("signInAgain")
                Text("Your chats and apps are still here.").tkFont(14).foregroundStyle(Color.soft).frame(maxWidth: .infinity)
            } else {
                RKGroup {
                    RKRow(icon: "folder", title: "Repositories", value: repositories, accessory: .plain)
                    RKDivider()
                    NavigationLink(value: SettingsRoute.storage) { RKRow(icon: "storage", title: "Storage", value: model.storageOwner) }
                    if let login = model.user?.login, let u = URL(string: "https://github.com/\(login)") {
                        RKDivider()
                        Button { openURL(u) } label: { RKRow(icon: "globe", title: "Open GitHub", accessory: .external) }
                    }
                }
                .buttonStyle(.plain)
                RKFootnote(model.token?.isGitHubApp == false ? "You signed in with a pasted key. It works until it ends or you remove it on GitHub." : "Rocket renews this sign-in by itself.")
                if let perms = model.tokenPermissions, !perms.summary.isEmpty {
                    RKGroup {
                        Button { withAnimation(.snappy) { details.toggle() } } label: { RKRow(icon: "shield", title: "What this sign-in can do", value: details ? "Hide" : "Show", accessory: .plain) }
                            .buttonStyle(.plain)
                        if details {
                            RKDivider()
                            Text(perms.summary.joined(separator: "\n")).tkFont(13, design: .monospaced).foregroundStyle(Color.soft)
                                .frame(maxWidth: .infinity, alignment: .leading).padding(16)
                        }
                    }
                }
            }
        }
        .pageHeader("GitHub", leading: .back)
        .refreshable { await model.loadGitHubRepos() }
        .task { if model.githubRepos == nil { await model.loadGitHubRepos() } }
    }

    /// The count, or that it couldn't be read; the dots are only while Rocket is asking.
    private var repositories: String {
        if let n = model.githubRepos?.count { return "\(n)" }
        return model.githubReposProblem == nil || model.githubReposLoading ? "…" : "Couldn't load"
    }
}

/// Where Rocket keeps your apps and chats.
struct StoragePage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        RKForm {
            RKFacts([("Kept in", model.storageOwner ?? "Not found yet"), ("Who can see it", "Only you"), ("Apps saved", "\(model.projects.visible.count)")])
            RKFootnote("It's a private place on GitHub called rocket-data. If it ever moves, Rocket looks for it and asks you. It never starts an empty one by itself.")
        }
        .pageHeader("Storage", leading: .back)
    }
}

/// Tools you allowed for 24 hours, with a way to take that back.
struct AllowancesPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let grants = model.integrations.items.flatMap { item in item.allowed.filter { $0.until > Date() }.map { (item, $0) } }
        RKForm {
            if grants.isEmpty {
                EmptyStateCard(icon: "shield", title: "Nothing allowed right now", text: "When you allow a tool for 24 hours, it shows up here so you can take that back.")
            } else {
                RKSection {
                    ForEach(Array(grants.enumerated()), id: \.offset) { _, pair in
                        let (item, a) = pair
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text("\(item.name), \(a.tool)")
                                Text("\(model.project(a.project)?.name ?? a.project), until \(a.until.formatted(date: .abbreviated, time: .shortened))").tkFont(14.5).foregroundStyle(Color.soft)
                            }
                            Spacer(minLength: 8)
                            Button("Take back") { model.revokeAllowance(integrationId: item.id, tool: a.tool, project: a.project) }.buttonStyle(PillButtonStyle())
                        }
                    }
                }
            }
        }
        .pageHeader("Allowed for 24 hours", leading: .back)
    }
}

/// The weekly locked copy of your projects: when it last ran, and one now.
struct BackupPage: View {
    @Environment(AppModel.self) private var model
    @State private var working = false
    @State private var done = false

    var body: some View {
        RKForm {
            RKFacts([("Last backup", model.lastWeeklyBackup.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? "None yet")])
            Button {
                working = true
                Task { done = (try? await model.makeWeeklyBackup()) != nil; working = false }
            } label: { if working { ProgressView() } else { Text(done ? "Backed up" : "Back up now") } }
            .buttonStyle(SecondaryButtonStyle())
            .disabled(working)
            RKFootnote("Once a week Rocket saves a locked copy of your projects to Files (On My iPhone › Rocket) or iCloud Drive.")
        }
        .pageHeader("Backup", leading: .back)
    }
}

/// The computer that builds your apps: how it's doing and what it is.
struct BuildComputerPage: View {
    @Environment(AppModel.self) private var model
    @State private var reconnecting = false

    var body: some View {
        let bc = model.buildComputer
        RKForm {
            BuildComputerCard(alwaysShow: true)
            if bc.onSprite {
                let m = bc.machine
                RKFacts([
                    ("Where", "Fly.io"),
                    ("Size", m.flatMap { m in m.cpus.flatMap { c in m.memoryGB.map { "\(c) CPUs, \($0) GB memory" } } } ?? "…"),
                    ("Room", m.flatMap { m in m.diskFreeGB.flatMap { f in m.diskTotalGB.map { "\(f) of \($0) GB free" } } } ?? "…"),
                    ("System", m?.os ?? "…"),
                    ("Rocket on it", version),
                ])
                Button {
                    reconnecting = true
                    Task { await model.retryBuildComputer(); await bc.loadMachine(); reconnecting = false }
                } label: { if reconnecting { ProgressView() } else { Text("Reconnect") } }
                .buttonStyle(SecondaryButtonStyle())
                .disabled(reconnecting)
                RKFootnote("It keeps every project and everything the AI installed. It sleeps when nothing is using it and wakes when you send a message.")
            } else {
                E2BCreditCard()
                HStack(spacing: 10) {
                    Button("Refresh models") { Task { await bc.loadModels(model) } }.buttonStyle(SecondaryButtonStyle())
                    if bc.isReady { Button("Pause") { Task { await bc.pause() } }.buttonStyle(SecondaryButtonStyle()) }
                }
                RKFootnote("It pauses itself when you're not building, and wakes when you send a message.")
            }
        }
        .pageHeader("Build computer", leading: .back)
        .task { await model.buildComputer.loadMachine() }
    }

    private var version: String {
        guard let c = model.buildComputer.machine?.commit, !c.isEmpty else { return "…" }
        return c == BuildComputer.commit ? "This version" : String(c.prefix(7))
    }
}

/// What's left of the E2B credit: an estimate (E2B has no balance to read), measured from what you started with.
struct E2BCreditCard: View {
    @Environment(AppModel.self) private var model
    @State private var start = ""

    var body: some View {
        let l = model.e2bCredit
        RKSection {
            VStack(alignment: .leading, spacing: 10) {
                LabeledContent("E2B credit left") { Text(String(format: "about $%.2f", l.leftUsd)).foregroundStyle(l.warning == nil ? Color.soft : Color.need).monospacedDigit() }
                FuelBar(fraction: 1 - l.usedUsd / max(l.startingCredit, 0.01), tint: l.warning == nil ? .ink : .need)
            }
            .padding(.vertical, 6)
            HStack {
                Text("Started with")
                Spacer()
                Text("$").foregroundStyle(Color.soft)
                TextField("100", text: $start).keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 80)
                    .onSubmit { if let v = Double(start.replacingOccurrences(of: ",", with: ".")) { model.setStartingCredit(v) } }
            }
        } footer: { Text("Rocket adds up the time your build computers run at E2B's prices. A new starting amount starts the count again.") }
        .onAppear { start = String(format: "%.0f", l.startingCredit) }
    }
}

/// One shared Supabase project ("rocket-apps") that gives your apps logins and saved data.
struct SupabasePage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @State private var token = ""
    @State private var working = false

    var body: some View {
        RKForm {
            if let p = model.supabaseProject {
                RKFacts([("Project", "rocket-apps"), ("State", p.status?.replacingOccurrences(of: "_", with: " ").lowercased().capitalizedFirst ?? "Ready"), ("Region", p.region ?? SupabaseAPI.region)])
                RKSection {
                    KeepAliveLine()
                    if let u = model.supabaseUsage { SupabaseMeter(usage: u).padding(.vertical, 8) }
                }
                if p.status?.contains("PAUSED") == true || p.status == "INACTIVE" {
                    Button(working ? "Waking…" : "Wake rocket-apps") { run { await model.wakeSupabase() } }.buttonStyle(AccentButtonStyle()).disabled(working)
                }
            } else if model.demo || Keychain.has(.supabaseToken) {
                RKFacts([("Supabase", "Connected")])
                Button(working ? "Making rocket-apps…" : "Make the shared rocket-apps project") { run { await model.createSupabaseProject() } }
                    .buttonStyle(AccentButtonStyle()).disabled(working || model.demo)
            } else {
                HStack(spacing: 8) {
                    SecureField("Supabase access token (sbp_…)", text: $token).tkFont(16).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("Paste") { token = UIPasteboard.general.string ?? "" }.buttonStyle(PillButtonStyle())
                }
                .fieldWell()
                Button("Connect") { run { await model.connectSupabase(token: token); token = "" } }.buttonStyle(AccentButtonStyle()).disabled(token.count < 20 || working)
                Button("Get a token from Supabase") { openURL(URL(string: "https://supabase.com/dashboard/account/tokens")!) }.buttonStyle(TextButtonStyle())
            }
            RKFootnote("Logins and saved data for the apps you build, all in one free Supabase project. Each app gets its own private space.")
        }
        .pageHeader("Supabase", leading: .back)
        .task {
            if model.supabaseProject == nil, Keychain.has(.supabaseToken) { await model.findSupabase() }
            else if model.supabaseProject != nil { await model.loadSupabaseHealth() }
        }
    }

    private func run(_ job: @escaping () async -> Void) {
        working = true
        Task { await job(); working = false }
    }
}

/// When rocket-apps last checked in (the 6-hourly job that stops it pausing).
struct KeepAliveLine: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        if let problem = model.keepAliveProblem {
            QuietNote(text: problem)
        } else if let s = model.keepAliveStatus {
            if s.needsAttention {
                QuietNote(text: "The last \(s.failuresInARow) check-ins couldn't reach rocket-apps. If it has paused, wake it.")
            } else {
                LabeledContent("Kept awake", value: "checked in \(s.at.formatted(.relative(presentation: .named)))")
            }
        } else {
            LabeledContent("Kept awake", value: "first check-in within 6 hours")
        }
    }
}

/// Room left in rocket-apps' free plan: its database (new changes wait at 90%) and files.
struct SupabaseMeter: View {
    let usage: SupabaseUsage

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            bar("Database", usage.databaseBytes, KeepAlive.databaseLimit, tint: usage.level == .block ? .bad : usage.level == .warn ? .need : .ink)
            bar("Files", usage.fileBytes, KeepAlive.storageLimit, tint: .ink)
            if usage.level != .fine {
                Text(usage.level == .block ? "Over 90% full: new database changes wait until there's room." : "Over 70% full. The free plan holds 500 MB.")
                    .tkFont(14).foregroundStyle(usage.level == .block ? Color.bad : Color.need)
            }
        }
    }

    private func bar(_ name: String, _ used: Int64, _ limit: Int64, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(name).foregroundStyle(Color.ink)
                Spacer()
                Text("\(ByteCountFormatter.string(fromByteCount: used, countStyle: .decimal)) of \(ByteCountFormatter.string(fromByteCount: limit, countStyle: .decimal))").foregroundStyle(Color.soft)
            }
            .tkFont(15.5)
            FuelBar(fraction: Double(used) / Double(max(limit, 1)), tint: tint, height: 5)
        }
        .accessibilityElement(children: .combine)
    }
}
