import SwiftUI
import RocketCore

/// The pages inside Settings.
enum SettingsRoute: Hashable { case appearance, keys, aiProviders, github, buildComputer, connectors, skills, phone, supabase, allowances, backup }

/// Settings, laid out like the reference apps: you and your fuel at the top, then short groups of rows that
/// each open their own page, then Sign out. Opened from your picture or the fuel pill on any main tab.
struct SettingsSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss
    @State private var path: [SettingsRoute] = Self.firstRoute
    @State private var confirmSignOut = false
    @State private var showLeftovers = false
    @State private var showWipe = LaunchOptions.screen == "settings-delete-all"

    static var firstRoute: [SettingsRoute] {
        switch LaunchOptions.screen {
        case "settings-allowances": return [.allowances]
        case "settings-keys": return [.aiProviders]
        case "settings-appearance": return [.appearance]
        case "settings-github", "settings-sign-in-ended": return [.github]
        default: return []
        }
    }

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        NavigationStack(path: $path) {
            list(t)
            .pageHeader("Settings", leading: .close, inline: true)
            .navigationDestination(for: SettingsRoute.self) { r in
                switch r {
                case .appearance: AppearancePage()
                case .keys, .aiProviders: AIProvidersPage()
                case .github: GitHubPage()
                case .buildComputer: BuildComputerPage()
                case .connectors: IntegrationsView()
                case .skills: SkillsPage()
                case .phone: PhonePage()
                case .supabase: SupabasePage()
                case .allowances: AllowancesPage()
                case .backup: BackupPage()
                }
            }
        }
        .environment(\.rkOnSheet, true)
        .task { await model.loadIntegrations() }
        .task { if model.flyCatalog == nil { await model.loadFly() } }
        .presentationDetents([.large])
        .presentationCornerRadius(40)
        .presentationBackground(t.sheet)
        .sheet(isPresented: $showWipe) { DeleteAllSheet() }
        .sheet(isPresented: $showLeftovers) { LeftoversSheet() }
        .confirmationDialog("Sign out of GitHub on this phone?", isPresented: $confirmSignOut, titleVisibility: .visible) {
            Button("Sign out", role: .destructive) { dismiss(); model.signOut() }
        } message: {
            Text(BuildComputer.machineURLSet ? "Your projects stay in your GitHub account and on Rocket's computer. Your OneProvider key stays on this iPhone." : "Your projects stay in your GitHub account. Your AI and E2B keys stay on this iPhone.")
        }
    }

    private func list(_ t: TK) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                NavigationLink(value: SettingsRoute.github) { accountCard(t) }
                    .buttonStyle(.plain)
                FuelCard()

                RKGroup {
                    NavigationLink(value: SettingsRoute.appearance) {
                        RKRow(icon: "circle.lefthalf.filled", title: "Appearance", value: themeTitle(appearance.theme))
                    }
                    RKDivider()
                    Button {
                        if let u = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(u) }
                    } label: { RKRow(icon: "bell", title: "Notifications", accessory: .external) }
                }
                .padding(.top, 4)

                // Each its own page (the owner asked, 19 Dec): where the AI comes from, what it can reach, what it knows.
                RKGroup {
                    NavigationLink(value: SettingsRoute.aiProviders) {
                        RKRow(icon: "sparkles", title: "AI providers", value: providersValue, valueColor: keysMissing ? Color.orange : nil)
                    }
                    .accessibilityIdentifier("aiProvidersRow")
                    RKDivider()
                    NavigationLink(value: SettingsRoute.connectors) {
                        RKRow(icon: "puzzlepiece.extension", title: "Connectors", value: connectorsValue)
                    }
                    .accessibilityIdentifier("connectorsRow")
                    RKDivider()
                    NavigationLink(value: SettingsRoute.skills) {
                        RKRow(icon: "wand.and.stars", title: "Skills", value: model.skills.isEmpty ? nil : "\(model.skills.count)")
                    }
                    .accessibilityIdentifier("skillsRow")
                    RKDivider()
                    NavigationLink(value: SettingsRoute.phone) {
                        RKRow(icon: "iphone", title: "On this iPhone", value: PhoneGroup.on.isEmpty ? "Off" : "\(PhoneGroup.on.count) on")
                    }
                    .accessibilityIdentifier("phoneRow")
                }

                RKGroup {
                    NavigationLink(value: SettingsRoute.github) {
                        RKRow(logo: "logo-github", title: "GitHub", value: model.signInEnded ? "Sign-in ended" : model.user?.login)
                    }
                    RKDivider()
                    NavigationLink(value: SettingsRoute.buildComputer) {
                        RKRow(icon: "cpu", title: "Build computer", value: buildStatus)
                    }
                    .accessibilityIdentifier("buildComputerRow")
                    // Supabase is a connector now (Connectors › Supabase); the old page only shows for a token saved before.
                    if Keychain.has(.supabaseToken) {
                        RKDivider()
                        NavigationLink(value: SettingsRoute.supabase) {
                            RKRow(icon: "cylinder.split.1x2", title: "Supabase", value: model.supabaseProject != nil ? "rocket-apps" : "Connected")
                        }
                        .accessibilityIdentifier("supabaseTile")
                    }
                }

                RKGroup {
                    // Only when you've let a connector act without asking for 24 hours, so you can take that back.
                    if grantsValue != "None" {
                        NavigationLink(value: SettingsRoute.allowances) {
                            RKRow(icon: "checkmark.shield", title: "Allowed for 24 hours", value: grantsValue)
                        }
                        RKDivider()
                    }
                    NavigationLink(value: SettingsRoute.backup) {
                        RKRow(icon: "externaldrive", title: "Backup",
                              value: model.lastWeeklyBackup.map { $0.formatted(date: .abbreviated, time: .omitted) } ?? "None yet")
                    }
                }

                RKGroup {
                    Button { showLeftovers = true } label: { RKRow(icon: "trash", title: "Old deleted apps") }
                        .accessibilityIdentifier("oldDeletedApps")
                }

                Button { confirmSignOut = true } label: {
                    Text("Sign out").foregroundStyle(.red)
                }
                .buttonStyle(SecondaryButtonStyle())
                .disabled(model.user == nil)
                .padding(.top, 14)

                Button { showWipe = true } label: {
                    Text("Delete all my data").tkFont(15, weight: .medium).foregroundStyle(.red.opacity(0.85))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .accessibilityIdentifier("deleteAll")

                Text("Rocket \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?") (\(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"))")
                    .tkFont(12).foregroundStyle(t.tertiary)
                    .frame(maxWidth: .infinity).padding(.top, 4).padding(.bottom, 20)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16).padding(.top, 4)
        }
        .scrollIndicators(.hidden)
    }

    private func themeTitle(_ th: ThemeChoice) -> String {
        switch th {
        case .dark: return "Dark"
        case .light: return "Light"
        default: return "System"
        }
    }

    private var keysMissing: Bool {
        !model.demo && (!Keychain.has(.oneproviderKey) || (!BuildComputer.machineURLSet && !Keychain.has(.e2bKeysProjectKey))) || model.keyBalance?.warning() != nil
    }

    private var keysValue: String {
        if model.keyBalance?.warning() != nil { return "Needs you" }
        if model.demo { return "All saved" }
        let missing = (BuildComputer.machineURLSet ? [Keychain.Item.oneproviderKey] : [.oneproviderKey, .e2bKeysProjectKey]).filter { !Keychain.has($0) }.count
        return missing == 0 ? "All saved" : "\(missing) missing"
    }

    private var providersValue: String {
        if keysMissing { return keysValue }
        let more = model.flyCatalog?.yourAIProviders.count ?? 0
        return more > 0 ? "OneProvider + \(more)" : "OneProvider"
    }

    private var connectorsValue: String? {
        let n = (model.flyCatalog?.yourServices.count ?? 0) + model.integrations.items.count
        return n > 0 ? "\(n) connected" : nil
    }

    private var grantsValue: String {
        let n = model.integrations.items.reduce(0) { $0 + $1.allowed.filter { $0.until > Date() }.count }
        return n == 0 ? "None" : "\(n)"
    }

    private var buildStatus: String {
        switch model.buildComputer.status {
        case .ready: return "Ready"
        case .working: return "Getting ready"
        case .failed: return "Problem"
        case .notSetUp: return "Paused"
        }
    }

    /// You: your GitHub picture, name and account. Tap for the GitHub page.
    private func accountCard(_ t: TK) -> some View {
        let name = model.user?.name ?? model.user?.login ?? "Not signed in"
        return HStack(spacing: 14) {
            AvatarImage(user: model.user, size: 52)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).tkFont(19, weight: .semibold).foregroundStyle(t.text).lineLimit(1)
                Text(model.signInEnded ? "Your GitHub sign-in has ended"
                     : model.user.map { "@\($0.login) · \(model.projects.visible.count) app\(model.projects.visible.count == 1 ? "" : "s")" } ?? "Sign in to keep apps on GitHub")
                    .tkFont(14).foregroundStyle(model.signInEnded ? Color.orange : t.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(t.tertiary)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(t.raised))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(t.hairline, lineWidth: 0.5))
        .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// System, Dark or Light, with a tick on the one in use.
struct AppearancePage: View {
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance

    var body: some View {
        let options: [(ThemeChoice, String, String)] = [(.system, "System", "iphone"), (.dark, "Dark", "moon"), (.light, "Light", "sun.max")]
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                RKGroup {
                    ForEach(Array(options.enumerated()), id: \.offset) { i, o in
                        let on = appearance.theme == o.0 || (o.0 == .system && ![.dark, .light].contains(appearance.theme))
                        Button { withAnimation(.snappy) { model.setTheme(o.0) } } label: {
                            HStack(spacing: 14) {
                                Image(systemName: o.2).font(.system(size: 18)).frame(width: 26)
                                Text(o.1).tkFont(17)
                                Spacer()
                                if on { Image(systemName: "checkmark").font(.system(size: 15, weight: .bold)) }
                            }
                            .foregroundStyle(Color.primary)
                            .padding(.horizontal, 16).frame(minHeight: 54).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(on ? .isSelected : [])
                        if i < options.count - 1 { RKDivider() }
                    }
                }
                RKFootnote("System follows your iPhone: dark at night if your iPhone is set that way.")
            }
            .padding(16)
        }
        .scrollIndicators(.hidden)
        .pageHeader("Appearance", leading: .back)
    }
}

/// Your keys: whether each one is saved on this iPhone, and Change keys.
struct KeysPage: View {
    /// From Connectors › AI models the fuel card comes first.
    var showFuel = false
    @Environment(AppModel.self) private var model
    @State private var changing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if showFuel { FuelCard() }
                if let w = model.keyBalance?.warning() {
                    Label(w, systemImage: "exclamationmark.triangle.fill")
                        .tkFont(14).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 6)
                }
                RKGroup {
                    keyRow(.oneproviderKey, "sparkles")
                    // Your computer on Fly.io keeps its keys in Fly's vault, so the E2B keys aren't used.
                    if !BuildComputer.machineURLSet {
                        RKDivider()
                        keyRow(.e2bKeysProjectKey, "lock.shield"); RKDivider()
                        keyRow(.e2bSandboxesProjectKey, "play.rectangle")
                    }
                }
                RKFootnote(BuildComputer.machineURLSet
                    ? "Your OneProvider key stays in this iPhone's Keychain, for the model list and your balance. Your computer on Fly.io uses its own copy from Fly's vault. Keys never go in a repository, chat or log."
                    : "Keys stay in this iPhone's Keychain. Rocket locks them away at E2B for your build computer, and never puts them in a repository, chat or log.")
                Button { changing = true } label: { Label("Change keys", systemImage: "key") }
                    .buttonStyle(SecondaryButtonStyle())
                    .padding(.top, 8)
            }
            .padding(16)
        }
        .scrollIndicators(.hidden)
        .pageHeader(showFuel ? "AI models" : "Keys", leading: .back)
        .sheet(isPresented: $changing) {
            NavigationStack {
                KeysForm(buttonTitle: "Save keys", onSaved: { changing = false })
                    .pageHeader("Change keys", leading: .close, inline: true)
                    .tkPage()
            }
        }
    }

    private func keyRow(_ item: Keychain.Item, _ icon: String) -> some View {
        let (value, color): (String, Color?) = {
            if item == .oneproviderKey, let b = model.keyBalance, b.warning() != nil {
                return (b.expiresAt.map { $0 <= Date() ? "Ran out" : "Runs out \($0.formatted(date: .abbreviated, time: .omitted))" } ?? "Paused", Color.orange)
            }
            if item == .oneproviderKey, let e = model.keyBalance?.expiresAt {
                return ("Saved · until \(e.formatted(date: .abbreviated, time: .omitted))", Color.green)
            }
            if model.demo || Keychain.has(item) { return ("Saved", Color.green) }
            return (item == .e2bSandboxesProjectKey ? "Optional" : "Not set", nil)
        }()
        return RKRow(icon: icon, title: Self.title(item), value: value, valueColor: color, accessory: .plain)
    }

    static func title(_ item: Keychain.Item) -> String {
        switch item {
        case .oneproviderKey: return "OneProvider"
        case .e2bKeysProjectKey: return "E2B · keys project"
        case .e2bSandboxesProjectKey: return "E2B · sandboxes project"
        default: return item.title
        }
    }
}

/// Your GitHub account: who you're signed in as, how, and what that sign-in can do.
struct GitHubPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 14) {
                    AvatarImage(user: model.user, size: 60)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.user?.name ?? model.user?.login ?? "Not signed in").tkFont(20, weight: .semibold)
                        if let login = model.user?.login { Text("@\(login)").tkFont(15).foregroundStyle(.secondary) }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 4).padding(.bottom, 4)
                if model.signInEnded {
                    VStack(alignment: .leading, spacing: 12) {
                        Label("Your GitHub sign-in has ended", systemImage: "exclamationmark.triangle.fill")
                            .tkFont(16, weight: .semibold).foregroundStyle(.orange)
                        Text("Sign in again to carry on. Your apps and chats stay on this iPhone.")
                            .tkFont(15).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        Button { model.signInAgain() } label: { Text("Sign in again") }
                            .buttonStyle(AccentButtonStyle())
                            .accessibilityIdentifier("signInAgain")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()
                }
                RKGroup {
                    RKRow(icon: "person.badge.key", title: "Signed in with",
                          value: model.signInEnded ? "Ended" : model.token?.isGitHubApp == false ? "A pasted token" : "Rocket's GitHub App", accessory: .plain)
                    RKDivider()
                    RKRow(icon: "square.stack", title: "Repositories", value: repositories, accessory: .plain)
                    RKDivider()
                    RKRow(icon: "lock", title: "Rocket's data", value: storedElsewhere.map { "In \($0) (private)" } ?? "rocket-data (private)", accessory: .plain)
                }
                if let perms = model.tokenPermissions, !perms.summary.isEmpty {
                    TKCaps("What this sign-in can do")
                    RKGroup {
                        ForEach(Array(perms.summary.enumerated()), id: \.offset) { i, line in
                            Text(line).tkFont(14, design: .monospaced).foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 16).padding(.vertical, 10)
                            if i < perms.summary.count - 1 { RKDivider(inset: 16) }
                        }
                    }
                }
                if let login = model.user?.login, let u = URL(string: "https://github.com/\(login)") {
                    Button { openURL(u) } label: { Label("Open GitHub", systemImage: "arrow.up.right") }
                        .buttonStyle(SecondaryButtonStyle())
                        .padding(.top, 8)
                }
            }
            .padding(16)
        }
        .scrollIndicators(.hidden)
        .pageHeader("GitHub", leading: .back)
        .refreshable { await model.loadGitHubRepos() }
        .task { if model.githubRepos == nil { await model.loadGitHubRepos() } }
    }

    /// The count, or that it couldn't be read; the dots are only while Rocket is asking.
    private var repositories: String {
        if model.signInEnded { return "Unknown" }
        if let n = model.githubRepos?.count { return "\(n)" }
        return model.githubReposProblem == nil || model.githubReposLoading ? "…" : "Couldn't load"
    }

    /// The account rocket-data is in, when it isn't the signed-in one.
    private var storedElsewhere: String? {
        guard let owner = model.storageOwner, let login = model.user?.login, owner.lowercased() != login.lowercased() else { return nil }
        return owner
    }
}

/// Tools you allowed for 24 hours, with Revoke.
struct AllowancesPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let grants = model.integrations.items.flatMap { item in
            item.allowed.filter { $0.until > Date() }.map { (item, $0) }
        }
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                if grants.isEmpty {
                    EmptyStateCard(icon: "checkmark.shield", title: "Nothing allowed right now",
                                   text: "When you allow a tool for 24 hours, it shows up here so you can take that back.")
                        .frame(minHeight: 360)
                } else {
                    RKGroup {
                        ForEach(Array(grants.enumerated()), id: \.offset) { i, pair in
                            let (item, a) = pair
                            HStack(alignment: .center, spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(item.name) · \(a.tool)").tkFont(16, weight: .medium)
                                    Text("\(projectName(a.project)) · until \(a.until.formatted(date: .abbreviated, time: .shortened))")
                                        .tkFont(13).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button { model.revokeAllowance(integrationId: item.id, tool: a.tool, project: a.project) } label: {
                                    Text("Revoke").foregroundStyle(.red)
                                }
                                .buttonStyle(PillButtonStyle())
                            }
                            .padding(.horizontal, 16).padding(.vertical, 12)
                            if i < grants.count - 1 { RKDivider(inset: 16) }
                        }
                    }
                }
            }
            .padding(16)
        }
        .scrollIndicators(.hidden)
        .pageHeader("Allowed tools", leading: .back)
    }

    private func projectName(_ slug: String) -> String {
        model.projects.projects.first { $0.slug == slug }?.name ?? slug
    }
}

/// The weekly encrypted backup: when it last ran, and Back up now.
struct BackupPage: View {
    @Environment(AppModel.self) private var model
    @State private var working = false
    @State private var done = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                RKGroup {
                    RKRow(icon: "externaldrive", title: "Last backup",
                          value: model.lastWeeklyBackup.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? "None yet", accessory: .plain)
                }
                RKFootnote("Once a week Rocket saves an encrypted copy of your projects and Canvas list to Files (On My iPhone › Rocket) or iCloud Drive, off the build computer.")
                Button {
                    working = true
                    Task { done = (try? await model.makeWeeklyBackup()) != nil; working = false }
                } label: {
                    if working { ProgressView() } else { Label(done ? "Backed up" : "Back up now", systemImage: done ? "checkmark" : "arrow.clockwise") }
                }
                .buttonStyle(SecondaryButtonStyle())
                .disabled(working)
                .padding(.top, 8)
            }
            .padding(16)
        }
        .scrollIndicators(.hidden)
        .pageHeader("Backup", leading: .back)
    }
}

/// The build computer: its state and, on Rocket's computer on Fly.io, what it is. (E2B's credit and Pause only for an E2B one.)
struct BuildComputerPage: View {
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @State private var reconnecting = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                BuildComputerCard(alwaysShow: true)
                if model.buildComputer.onSprite {
                    RKGroup {
                        RKRow(icon: "cloud", title: "Where", value: "Fly.io", accessory: .plain)
                        RKDivider()
                        RKRow(icon: "cpu", title: "Size", value: sizeLine, accessory: .plain)
                        RKDivider()
                        RKRow(icon: "internaldrive", title: "Room", value: diskLine, accessory: .plain)
                        RKDivider()
                        RKRow(icon: "terminal", title: "System", value: model.buildComputer.machine?.os ?? "…", accessory: .plain)
                        RKDivider()
                        RKRow(icon: "number", title: "Rocket on it", value: versionLine, accessory: .plain)
                    }
                    Button {
                        reconnecting = true
                        Task { await model.retryBuildComputer(); await model.buildComputer.loadMachine(); reconnecting = false }
                    } label: {
                        if reconnecting { ProgressView() } else { Label("Reconnect", systemImage: "arrow.triangle.2.circlepath") }
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    .disabled(reconnecting)
                    .padding(.top, 6)
                    RKFootnote("Your own computer: it keeps every project, everything the AI installed and its work between chats and updates. It sleeps when nothing is using it and wakes when you send a message.")
                } else {
                    E2BCreditCard()
                    HStack(spacing: 10) {
                        Button { Task { await model.buildComputer.loadModels(model) } } label: { Label("Refresh models", systemImage: "arrow.clockwise") }
                            .buttonStyle(SecondaryButtonStyle())
                        if model.buildComputer.isReady {
                            Button { Task { await model.buildComputer.pause() } } label: { Label("Pause", systemImage: "pause") }
                                .buttonStyle(SecondaryButtonStyle())
                        }
                    }
                    .padding(.top, 6)
                    RKFootnote("It pauses itself when you're not building, and wakes up when you send a message.")
                }
            }
            .padding(16)
        }
        .scrollIndicators(.hidden)
        .pageHeader("Build computer", leading: .back)
        .task { await model.buildComputer.loadMachine() }
    }

    private var sizeLine: String {
        guard let m = model.buildComputer.machine, let c = m.cpus, let g = m.memoryGB else { return "…" }
        return "\(c) CPUs · \(g) GB memory"
    }

    private var diskLine: String {
        guard let m = model.buildComputer.machine, let f = m.diskFreeGB, let tot = m.diskTotalGB else { return "…" }
        return "\(f) GB free of \(tot) GB"
    }

    private var versionLine: String {
        guard let c = model.buildComputer.machine?.commit, !c.isEmpty else { return "…" }
        return c == BuildComputer.commit ? "This version" : String(c.prefix(7))
    }
}

struct SettingsRow: View {
    var title: String
    var icon: String
    init(_ title: String, _ icon: String, _ tint: Color = .primary) { self.title = title; self.icon = icon }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon.replacingOccurrences(of: ".fill", with: ""))
                .font(.system(size: 17, weight: .regular)).foregroundStyle(.secondary)
                .frame(width: 30, height: 30)
            Text(title)
        }
    }
}

/// Step 6: one shared Supabase project ("rocket-apps") gives apps logins and saved data.
/// The token stays on this phone; Rocket applies each app's database changes itself.
struct SupabaseSection: View {
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.openURL) private var openURL
    @State private var token = ""
    @State private var working = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TKCaps("Apps that remember things")
            TKRow {
                VStack(alignment: .leading, spacing: 12) {
                    if let p = model.supabaseProject {
                        HStack {
                            SettingsRow("rocket-apps", "cylinder.split.1x2.fill", .green)
                            Spacer()
                            Text(p.status?.replacingOccurrences(of: "_", with: " ").capitalized ?? "Ready").font(.footnote).foregroundStyle(.secondary)
                        }
                        HStack { Text("Region"); Spacer(); Text(p.region ?? SupabaseAPI.region).foregroundStyle(.secondary) }.tkFont(15)
                        if p.status?.contains("PAUSED") == true || p.status == "INACTIVE" {
                            Button {
                                working = true
                                Task { await model.wakeSupabase(); working = false }
                            } label: { Label(working ? "Waking…" : "Wake rocket-apps", systemImage: "sunrise.fill") }
                            .foregroundStyle(appearance.accentText).disabled(working)
                        }
                        KeepAliveLine()
                        if let u = model.supabaseUsage { SupabaseMeter(usage: u) }
                    } else if model.demo || Keychain.has(.supabaseToken) {
                        HStack {
                            SettingsRow("Supabase", "cylinder.split.1x2.fill", .green)
                            Spacer()
                            Label("Connected", systemImage: "lock.fill").font(.footnote).foregroundStyle(.green)
                        }
                        Button {
                            working = true
                            Task { await model.createSupabaseProject(); working = false }
                        } label: { Label(working ? "Making rocket-apps…" : "Make the shared rocket-apps project", systemImage: "plus.circle.fill") }
                        .foregroundStyle(appearance.accentText)
                        .disabled(working || model.demo)
                    } else {
                        SecureField("Supabase access token (sbp_…)", text: $token)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                        HStack {
                            Button("Paste") { token = UIPasteboard.general.string ?? "" }
                            Spacer()
                            Button("Connect") {
                                working = true
                                Task { await model.connectSupabase(token: token); token = ""; working = false }
                            }
                            .fontWeight(.semibold)
                            .disabled(token.count < 20 || working)
                        }
                        .foregroundStyle(appearance.accentText)
                        Button { openURL(URL(string: "https://supabase.com/dashboard/account/tokens")!) } label: {
                            Label("Get a token from Supabase", systemImage: "arrow.up.right.square")
                        }
                        .foregroundStyle(appearance.accentText)
                    }
                }
                .padding(.vertical, 4)
            }
            Text("Optional. Logins and saved data for the apps you build, all in one free Supabase project. Each app gets its own private space.")
                .tkFont(12).foregroundStyle(.secondary).padding(.horizontal, 6)
                .fixedSize(horizontal: false, vertical: true)
        }
        .task {
            if model.supabaseProject == nil, Keychain.has(.supabaseToken) { await model.findSupabase() }
            else if model.supabaseProject != nil { await model.loadSupabaseHealth() }
        }
    }
}

/// When rocket-apps last checked in (the 6-hourly job that stops it pausing).
struct KeepAliveLine: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        if let problem = model.keepAliveProblem {
            Label(problem, systemImage: "exclamationmark.triangle.fill").tkFont(13).foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
        } else if let s = model.keepAliveStatus {
            if s.needsAttention {
                Label("The last \(s.failuresInARow) check-ins couldn't reach rocket-apps. If it has paused, wake it.", systemImage: "exclamationmark.triangle.fill")
                    .tkFont(13).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            } else {
                HStack {
                    Text("Kept awake")
                    Spacer()
                    Text("checked in \(s.at.formatted(.relative(presentation: .named)))").foregroundStyle(.secondary)
                }
                .tkFont(15)
            }
        } else {
            HStack { Text("Kept awake"); Spacer(); Text("first check-in within 6 hours").foregroundStyle(.secondary) }.tkFont(15)
        }
    }
}

/// rocket-apps' free-plan room: database (warns at 70%, new database changes wait at 90%) and files.
struct SupabaseMeter: View {
    let usage: SupabaseUsage
    @Environment(Appearance.self) private var appearance

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            bar("Database", usage.databaseBytes, KeepAlive.databaseLimit,
                tint: usage.level == .block ? .red : usage.level == .warn ? .orange : appearance.accentColor)
            bar("Files", usage.fileBytes, KeepAlive.storageLimit, tint: appearance.accentColor)
            if usage.level != .fine {
                Text(usage.level == .block ? "Over 90% full: new database changes wait until there's room." : "Over 70% full. The free plan holds 500 MB.")
                    .tkFont(12).foregroundStyle(usage.level == .block ? .red : .orange)
            }
        }
    }

    private func bar(_ name: String, _ used: Int64, _ limit: Int64, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(name)
                Spacer()
                Text("\(ByteCountFormatter.string(fromByteCount: used, countStyle: .decimal)) of \(ByteCountFormatter.string(fromByteCount: limit, countStyle: .decimal))")
                    .foregroundStyle(.secondary)
            }
            .tkFont(14)
            FuelBar(fraction: Double(used) / Double(max(limit, 1)), tint: tint, height: 5)
        }
        .accessibilityElement(children: .combine)
    }
}
