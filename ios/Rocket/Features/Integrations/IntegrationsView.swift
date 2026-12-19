import SwiftUI
import UserNotifications
import RocketCore

/// Connectors on their own, from the + menu in any message box.
struct ConnectorsSheet: View {
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        NavigationStack { IntegrationsView(closes: true) }
            .environment(\.rkOnSheet, true)
            .presentationDetents([.large])
            .presentationCornerRadius(40)
            .presentationBackground(t.sheet)
    }
}

/// Connectors: everything Rocket can reach, laid out like the reference apps' Integrations page.
/// Built in (GitHub, AI models, build computer, Supabase), connectors (MCP servers), web services, skills,
/// and things on this iPhone (two shown, the rest under More).
struct IntegrationsView: View {
    /// The Connectors tab (your picture top left) rather than a page pushed from elsewhere (a back button).
    var isTab = false
    /// Opened on its own from the + menu: a close button instead of back.
    var closes = false
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme
    @State private var notificationsOn = false
    @State private var adding: Integration.Kind? = (LaunchOptions.screen == "integrations-add-tool" || LaunchOptions.screen == "integrations-mcp-list") ? .mcp : nil
    @State private var addingSkill = LaunchOptions.screen == "integrations-add-skill" || LaunchOptions.screen == "integrations-skill-search"
    @State private var opened: String?
    @State private var phoneOn = PhoneGroup.on
    @State private var phoneProblem: String?
    @State private var showSkills = false
    @State private var showAllPhone = LaunchOptions.screen?.hasPrefix("integrations-phone") == true

    var body: some View {
        withHeader(content)
        .sheet(isPresented: $showSkills) { SkillsListSheet() }
        .sheet(item: $adding) { k in AddServiceSheet(kind: k, demoChecked: model.demo && LaunchOptions.screen == "integrations-add-tool").preferredColorScheme(appearance.palette.scheme) }
        .sheet(isPresented: $addingSkill) { AddSkillSheet(demoReview: model.demo && LaunchOptions.screen == "integrations-add-skill", demoSearch: model.demo && LaunchOptions.screen == "integrations-skill-search") }
        .sheet(item: Binding(get: { opened.map(OpenedID.init) }, set: { opened = $0?.id })) { o in IntegrationDetailSheet(id: o.id) }
        .task { if model.githubRepos == nil { await model.loadGitHubRepos() } }
        .task {
            await model.loadIntegrations()
            await model.loadSkills(nil)
            let st = await UNUserNotificationCenter.current().notificationSettings()
            notificationsOn = st.authorizationStatus == .authorized || st.authorizationStatus == .provisional || model.demo
        }
        .task {
            if model.supabaseProject == nil, Keychain.has(.supabaseToken) { await model.findSupabase() }
        }
    }

    private var content: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        return ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    TKCaps("Built in")
                    RKGroup {
                        NavigationLink { GitHubPage().tkPage() } label: {
                            RKRow(logo: "logo-github", title: "GitHub", value: model.user.map { "@\($0.login)" } ?? "Not signed in")
                        }
                        RKDivider()
                        NavigationLink { KeysPage(showFuel: true).tkPage() } label: {
                            RKRow(icon: "sparkles", title: "AI models", value: aiValue, valueColor: aiValueColor)
                        }
                        RKDivider()
                        NavigationLink { BuildComputerPage().tkPage() } label: {
                            RKRow(icon: "cpu", title: "Build computer", value: buildValue)
                        }
                        RKDivider()
                        NavigationLink { SupabasePage().tkPage() } label: {
                            RKRow(icon: "cylinder.split.1x2", title: "Supabase",
                                  value: model.supabaseProject != nil ? "rocket-apps" : (model.demo || Keychain.has(.supabaseToken)) ? "Connected" : "Not set")
                        }
                        .accessibilityIdentifier("supabaseTile")
                    }

                    TKCaps("Connectors")
                    RKGroup {
                        serviceRows(t, .mcp, "server.rack")
                        serviceRows(t, .webapi, "network")
                        addRow(t, "Browse connectors…") { adding = .mcp }
                        RKDivider()
                        addRow(t, "Add a web service…") { adding = .webapi }
                    }

                    TKCaps("Skills")
                    RKGroup {
                        addRow(t, "Add a skill…") { addingSkill = true }
                    }
                    RKGroup {
                        Button { showSkills = true } label: {
                            RKRow(icon: "wand.and.stars", title: "Built-in skills", value: countLabel(builtinSkills.count, "skill"))
                        }
                        if !ownSkills.isEmpty {
                            RKDivider()
                            Button { showSkills = true } label: {
                                RKRow(icon: "person.crop.square", title: "Your skills", value: countLabel(ownSkills.count, "skill"))
                            }
                        }
                    }
                    .padding(.top, 4)
                    RKFootnote("On in every project unless switched off in its menu.")

                    TKCaps("On this iPhone")
                    RKGroup {
                        let rows = phoneRows
                        let shown = showAllPhone ? rows : Array(rows.prefix(2))
                        ForEach(Array(shown.enumerated()), id: \.element.id) { i, r in
                            phoneRow(t, r)
                            if i < shown.count - 1 { RKDivider() }
                        }
                    }
                    if !showAllPhone {
                        Button { withAnimation(.snappy) { showAllPhone = true } } label: {
                            HStack(spacing: 5) {
                                Text(moreTitle)
                                Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold))
                            }
                            .tkFont(14, weight: .medium).foregroundStyle(t.secondary)
                            .padding(.horizontal, 10).frame(minHeight: 40).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("phoneMore")
                    }
                    if let phoneProblem {
                        Text(phoneProblem).tkFont(13).foregroundStyle(.orange).padding(.horizontal, 6)
                    }
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
    }

    @ViewBuilder private func withHeader<V: View>(_ v: V) -> some View {
        if isTab {
            v.tabHeader(TabTopBar(title: "Connectors"))
        } else if closes {
            v.pageHeader("Connectors", leading: .close)
        } else {
            v.pageHeader("Connectors", leading: .back)
        }
    }

    private var aiValue: String {
        if let left = model.prepaidFuel.lastSeen { return String(format: "$%.2f fuel", left) }
        return (model.demo || Keychain.has(.oneproviderKey)) ? "Connected" : "Not set"
    }

    private var aiValueColor: Color? {
        model.keyBalance?.warning() != nil || (model.prepaidFuel.fraction ?? 1) <= 0.1 ? Color.orange : nil
    }

    private var buildValue: String {
        switch model.buildComputer.status {
        case .ready: return "Running"
        case .working: return "Getting ready"
        case .failed: return "Problem"
        case .notSetUp: return (model.demo || Keychain.has(.e2bKeysProjectKey)) ? "Paused" : "Not set"
        }
    }

    private var moreTitle: String {
        let hidden = phoneRows.dropFirst(2)
        let on = hidden.filter(\.on).count
        return on > 0 ? "More (\(on) on)" : "More"
    }

    private var builtinSkills: [SkillInfo] { model.skills.filter { $0.scope == "builtin" } }
    private var ownSkills: [SkillInfo] { model.skills.filter { $0.scope != "builtin" } }

    private func countLabel(_ n: Int, _ word: String) -> String { "\(n) \(word)\(n == 1 ? "" : "s")" }

    private struct PhoneRow: Identifiable { var id: String; var title: String; var icon: String; var on: Bool; var group: PhoneGroup? }
    private var phoneRows: [PhoneRow] {
        PhoneGroup.allCases.map { PhoneRow(id: $0.rawValue, title: $0.title, icon: $0.icon, on: phoneOn.contains($0), group: $0) }
            + [PhoneRow(id: "notifications", title: "Notifications", icon: "bell.badge", on: notificationsOn, group: nil)]
    }

    @ViewBuilder
    private func phoneRow(_ t: TK, _ r: PhoneRow) -> some View {
        HStack(spacing: 14) {
            glyph(t, r.icon)
            if let g = r.group {
                VStack(alignment: .leading, spacing: 2) {
                    Text(g.title).tkFont(17).foregroundStyle(t.text)
                    Text(g.detail).tkFont(13).foregroundStyle(t.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Toggle(g.title, isOn: Binding(get: { phoneOn.contains(g) }, set: { on in Task { await setPhone(g, on) } }))
                    .labelsHidden()
                    .tint(.green)
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Notifications").tkFont(17).foregroundStyle(t.text)
                    Text("Done and needs-you alerts").tkFont(13).foregroundStyle(t.secondary)
                }
                Spacer(minLength: 8)
                Button {
                    if let u = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(u) }
                } label: {
                    HStack(spacing: 5) {
                        Text(notificationsOn ? "On" : "Off").tkFont(15).foregroundStyle(t.secondary)
                        Image(systemName: "arrow.up.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(t.tertiary)
                    }
                    .frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Notifications \(notificationsOn ? "on" : "off"). Open the iPhone's Settings")
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .frame(minHeight: 60)
    }

    /// The connectors or web services you've added, each with a divider under it (the add rows follow).
    @ViewBuilder
    private func serviceRows(_ t: TK, _ kind: Integration.Kind, _ icon: String) -> some View {
        ForEach(model.integrations.items.filter { $0.kind == kind }) { item in
            Button { opened = item.id } label: {
                RKRow(icon: icon, title: item.name, subtitle: item.host,
                      value: item.projects.isEmpty ? "Not in use" : "In \(item.projects.count) project\(item.projects.count == 1 ? "" : "s")")
            }
            .buttonStyle(.plain)
            RKDivider()
        }
    }

    /// "+ Add …": a plus in a small rounded tile, like the reference apps.
    private func addRow(_ t: TK, _ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: "plus").font(.system(size: 15, weight: .semibold)).foregroundStyle(t.text)
                    .frame(width: 30, height: 30)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(t.text.opacity(t.dark ? 0.1 : 0.07)))
                Text(title).tkFont(17).foregroundStyle(t.text)
                Spacer()
            }
            .padding(.horizontal, 14).frame(minHeight: 54).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// A plain outline symbol in a fixed column, so the row text lines up with the other rows.
    private func glyph(_ t: TK, _ icon: String) -> some View {
        Image(systemName: icon).font(.system(size: 18, weight: .regular)).foregroundStyle(t.text)
            .frame(width: 26)
    }

    private func setPhone(_ g: PhoneGroup, _ on: Bool) async {
        phoneProblem = nil
        if on, !model.demo, !(await PhoneTools.requestAccess(g)) {
            phoneProblem = "iOS didn't give Rocket \(g.title) access. Turn it on in the iPhone's Settings › Rocket."
            return
        }
        var s = PhoneGroup.on
        if on { s.insert(g) } else { s.remove(g) }
        PhoneGroup.on = s
        phoneOn = s
    }
}

/// A green or grey dot with a word.
private struct StatusDot: View {
    var on: Bool
    var text: String
    var light = false
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(on ? TK.done : Color.gray).frame(width: 7, height: 7)
            Text(text).tkFont(13, weight: .medium).opacity(light ? 0.75 : 0.6)
        }
    }
}

/// Every skill Rocket can use (built in and yours), opened from Integrations › Skills.
struct SkillsListSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                let groups: [(String, [SkillInfo])] = [("Yours", model.skills.filter { $0.scope != "builtin" }), ("Built in", model.skills.filter { $0.scope == "builtin" })]
                ForEach(groups, id: \.0) { g in
                    if !g.1.isEmpty {
                        Section("\(g.0) · \(g.1.count)") {
                            ForEach(g.1) { s in
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack {
                                        Text(s.name).tkFont(15, weight: .medium).lineLimit(1)
                                        Spacer()
                                        if s.scope != "builtin" { Text(s.scope.capitalized).tkFont(11, weight: .semibold).foregroundStyle(.secondary) }
                                    }
                                    Text(s.description).tkFont(12).foregroundStyle(.secondary).lineLimit(3)
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    }
                }
                if model.skills.isEmpty { Text("Skills show up once your build computer has started.").foregroundStyle(.secondary) }
            }
            .navigationTitle("Skills")
            .tkOpaqueSheet()
            .navigationBarTitleDisplayMode(.large)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

private struct OpenedID: Identifiable { var id: String }
extension Integration.Kind: Identifiable { public var id: String { rawValue } }

/// Supabase setup, opened from the Supabase tile: paste the token, connect, or get one from Supabase.
struct SupabasePage: View {
    var body: some View {
        ScrollView {
            SupabaseSection().padding(16)
        }
        .scrollIndicators(.hidden)
        .pageHeader("Supabase", leading: .back)
    }
}
