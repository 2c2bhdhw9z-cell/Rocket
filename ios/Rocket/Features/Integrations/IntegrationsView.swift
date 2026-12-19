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

/// Connectors: the services Rocket's AI can use, laid out like the reference apps' connector directories (search,
/// categories, a logo for each, Connect). The list is Fly.io's connector catalog, read by Rocket's computer. Connect
/// opens Fly.io's page for that service once (sign in or paste its key there); the key stays with Fly.io and Rocket's
/// computer calls the service through Fly's gateway. AI providers, skills and the iPhone's own data have their own pages.
struct IntegrationsView: View {
    /// Opened on its own from the + menu: a close button instead of back.
    var closes = false
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var query = ""
    @State private var category: String?
    @State private var opened: FlyConnection?
    @State private var openedOld: String?
    @State private var loading = false
    /// A Connect tap sent the owner to Fly.io: read the list again when they come back.
    @State private var awaitingReturn = false

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                searchField(t)
                if let c = model.flyCatalog {
                    chips(t, c)
                    if category == nil, query.isEmpty, !c.yourServices.isEmpty {
                        TKCaps("Connected")
                        RKGroup {
                            ForEach(Array(c.yourServices.enumerated()), id: \.element.id) { i, conn in
                                Button { opened = conn } label: { connectedRow(t, conn) }.buttonStyle(.plain)
                                if i < c.yourServices.count - 1 { RKDivider(inset: 70) }
                            }
                        }
                    }
                    let list = c.services(category: category, query: query)
                    TKCaps(category.map(FlyCatalog.title(category:)) ?? (query.isEmpty ? "All connectors" : "Results"))
                    if list.isEmpty {
                        Text("No connectors match “\(query)”.").tkFont(14).foregroundStyle(t.secondary)
                            .frame(maxWidth: .infinity).padding(.vertical, 24)
                    } else {
                        RKGroup {
                            ForEach(Array(list.enumerated()), id: \.element.id) { i, s in
                                serviceRow(t, s, connected: c.isConnected(s.provider))
                                if i < list.count - 1 { RKDivider(inset: 70) }
                            }
                        }
                    }
                    RKFootnote("Connect opens Fly.io, where you sign in to the service or paste its key once. The key stays with Fly.io: Rocket's computer uses the service through Fly.io and never holds it. Rocket's AI can then use it in every project, and asks you first before sending, buying, deleting or changing anything outside your project.")
                } else if let p = model.flyProblem {
                    problemCard(t, p)
                } else {
                    HStack(spacing: 10) { ProgressView(); Text("Getting the connectors from Rocket's computer…").tkFont(14).foregroundStyle(t.secondary) }
                        .frame(maxWidth: .infinity).padding(.vertical, 40)
                }
                if !model.integrations.items.isEmpty { olderIntegrations(t) }
            }
            .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .refreshable { await model.loadFly() }
        .pageHeader("Connectors", leading: closes ? .close : .back)
        .task {
            if model.flyCatalog == nil { await model.loadFly() }
            await model.loadIntegrations()
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active, awaitingReturn else { return }
            awaitingReturn = false
            Task { await model.loadFly() }
        }
        .sheet(item: $opened) { c in FlyConnectionSheet(connection: c) }
        .sheet(item: Binding(get: { openedOld.map(OpenedID.init) }, set: { openedOld = $0?.id })) { o in IntegrationDetailSheet(id: o.id) }
    }

    private func searchField(_ t: TK) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(.system(size: 15, weight: .medium)).foregroundStyle(t.secondary)
            TextField("Search connectors", text: $query)
                .tkFont(16).foregroundStyle(t.text).autocorrectionDisabled().textInputAutocapitalization(.never)
            if !query.isEmpty {
                Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(t.tertiary) }
                    .buttonStyle(.plain).accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 14).frame(minHeight: 46)
        .background(Capsule().fill(t.raised))
        .overlay(Capsule().strokeBorder(t.hairline))
    }

    private func chips(_ t: TK, _ c: FlyCatalog) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                chip(t, "All", on: category == nil) { category = nil }
                ForEach(c.serviceCategories, id: \.self) { k in
                    chip(t, FlyCatalog.title(category: k), on: category == k) { category = k }
                }
            }
            .padding(.horizontal, 16)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -16)
    }

    private func chip(_ t: TK, _ title: String, on: Bool, _ action: @escaping () -> Void) -> some View {
        Button { withAnimation(.snappy) { action() } } label: {
            Text(title).tkFont(14, weight: on ? .semibold : .medium)
                .foregroundStyle(on ? t.page : t.text)
                .padding(.horizontal, 14).frame(minHeight: 36)
                .background(Capsule().fill(on ? t.text : t.raised))
                .overlay(Capsule().strokeBorder(on ? Color.clear : t.hairline))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func connectedRow(_ t: TK, _ c: FlyConnection) -> some View {
        HStack(spacing: 14) {
            ConnectorLogo(provider: c.provider, name: c.name, logo: c.logo)
            VStack(alignment: .leading, spacing: 2) {
                Text(c.name).tkFont(16, weight: .medium).foregroundStyle(t.text).lineLimit(1)
                Text(c.account.map { "Connected as \($0)" } ?? "Connected").tkFont(13).foregroundStyle(t.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(t.tertiary)
        }
        .padding(.horizontal, 14).frame(minHeight: 66).contentShape(Rectangle())
    }

    private func serviceRow(_ t: TK, _ s: FlyConnector, connected: Bool) -> some View {
        Button {
            if connected, let c = model.flyCatalog?.connections(for: s.provider).first { opened = c; return }
            connect(s)
        } label: {
            HStack(spacing: 14) {
                ConnectorLogo(provider: s.provider, name: s.name)
                VStack(alignment: .leading, spacing: 2) {
                    Text(s.name).tkFont(16, weight: .medium).foregroundStyle(t.text).lineLimit(1)
                    Text(s.description).tkFont(13).foregroundStyle(t.secondary).lineLimit(2)
                }
                Spacer(minLength: 8)
                if connected {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark").font(.system(size: 11, weight: .bold))
                        Text("Connected").tkFont(13, weight: .medium)
                    }
                    .foregroundStyle(t.secondary)
                } else {
                    Text("Connect").tkFont(13, weight: .semibold).foregroundStyle(t.text)
                        .padding(.horizontal, 13).frame(minHeight: 32)
                        .background(Capsule().fill(t.text.opacity(t.dark ? 0.12 : 0.07)))
                }
            }
            .padding(.horizontal, 14).frame(minHeight: 66).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(connected ? "\(s.name), connected" : "Connect \(s.name)")
    }

    private func connect(_ s: FlyConnector) {
        guard let raw = s.setupUrl, let u = URL(string: raw) else { return }
        awaitingReturn = true
        openURL(u)
    }

    private func problemCard(_ t: TK, _ p: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(p, systemImage: "exclamationmark.triangle.fill").tkFont(14).foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                loading = true
                Task { await model.loadFly(); loading = false }
            } label: { if loading { ProgressView() } else { Label("Try again", systemImage: "arrow.clockwise") } }
                .buttonStyle(SecondaryButtonStyle())
        }
        .padding(.vertical, 12)
    }

    /// Tool servers and web services added in older versions of Rocket (before Fly.io connectors).
    private func olderIntegrations(_ t: TK) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            TKCaps("Added in Rocket")
            RKGroup {
                let items = model.integrations.items
                ForEach(Array(items.enumerated()), id: \.element.id) { i, item in
                    Button { openedOld = item.id } label: {
                        RKRow(icon: item.kind == .mcp ? "server.rack" : "network", title: item.name, subtitle: item.host,
                              value: item.projects.isEmpty ? "Not in use" : "In \(item.projects.count) project\(item.projects.count == 1 ? "" : "s")")
                    }
                    .buttonStyle(.plain)
                    if i < items.count - 1 { RKDivider() }
                }
            }
        }
    }
}

/// One service the owner connected through Fly.io: who it's connected as, what Rocket does with it, and where to manage it.
struct FlyConnectionSheet: View {
    let connection: FlyConnection
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 14) {
                        ConnectorLogo(provider: connection.provider, name: connection.name, size: 56, logo: connection.logo)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(connection.name).tkFont(20, weight: .semibold).foregroundStyle(t.text)
                            Text(connection.account.map { "Connected as \($0)" } ?? "Connected").tkFont(14).foregroundStyle(t.secondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.bottom, 4)
                    Text(connection.ai
                         ? "Its models are in the model menu. Pick one there and Rocket's chats run on it."
                         : "Rocket's AI can use \(connection.name) in every project. It asks you first before sending, buying, deleting or changing anything outside your project.")
                        .tkFont(15).foregroundStyle(t.text).fixedSize(horizontal: false, vertical: true)
                    Text("The key stays with Fly.io. Rocket's computer reaches \(connection.name) through Fly.io and never holds it.")
                        .tkFont(13).foregroundStyle(t.secondary).fixedSize(horizontal: false, vertical: true)
                    if let m = connection.manageUrl, let u = URL(string: m) {
                        Button { openURL(u) } label: { Label("Manage or remove in Fly.io", systemImage: "arrow.up.right") }
                            .buttonStyle(SecondaryButtonStyle())
                            .padding(.top, 6)
                    }
                }
                .padding(20)
            }
            .navigationTitle(connection.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .tkOpaqueSheet()
        }
        .presentationDetents([.medium, .large])
    }
}

/// Skills: what Rocket's AI knows how to do, on their own page. Add one, and see yours and the built-in ones.
struct SkillsPage: View {
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme
    @State private var adding = LaunchOptions.screen == "integrations-add-skill" || LaunchOptions.screen == "integrations-skill-search"

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        let yours = model.skills.filter { $0.scope != "builtin" }
        let builtin = model.skills.filter { $0.scope == "builtin" }
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                RKGroup {
                    Button { adding = true } label: {
                        HStack(spacing: 14) {
                            Image(systemName: "plus").font(.system(size: 15, weight: .semibold)).foregroundStyle(t.text)
                                .frame(width: 30, height: 30)
                                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(t.text.opacity(t.dark ? 0.1 : 0.07)))
                            Text("Add a skill").tkFont(17).foregroundStyle(t.text)
                            Spacer()
                        }
                        .padding(.horizontal, 14).frame(minHeight: 54).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                RKFootnote("From skills.sh, a GitHub link, or Files. Rocket reads a skill and shows you what's in it before it's added.")
                if !yours.isEmpty {
                    TKCaps("Yours")
                    skillList(t, yours)
                }
                TKCaps("Built in")
                skillList(t, builtin)
                RKFootnote("Every skill is on in every project. Switch one off for a project from that project's menu.")
            }
            .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
        .pageHeader("Skills", leading: .back)
        .task { await model.loadSkills(nil) }
        .sheet(isPresented: $adding, onDismiss: { Task { await model.loadSkills(nil) } }) {
            AddSkillSheet(demoReview: model.demo && LaunchOptions.screen == "integrations-add-skill", demoSearch: model.demo && LaunchOptions.screen == "integrations-skill-search")
        }
    }

    private func skillList(_ t: TK, _ list: [SkillInfo]) -> some View {
        RKGroup {
            ForEach(Array(list.enumerated()), id: \.element.id) { i, s in
                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: s.scope == "builtin" ? "wand.and.stars" : "person.crop.square").font(.system(size: 17)).foregroundStyle(t.text)
                        .frame(width: 26).padding(.top, 2)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(s.name).tkFont(16, weight: .medium).foregroundStyle(t.text).lineLimit(1)
                            Spacer(minLength: 6)
                            if s.scope != "builtin" && s.scope != "global" {
                                Text(model.projects.projects.first { $0.slug == s.scope }?.name ?? s.scope.capitalized)
                                    .tkFont(11, weight: .semibold).foregroundStyle(t.secondary)
                            }
                        }
                        Text(s.description).tkFont(13).foregroundStyle(t.secondary).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
                if i < list.count - 1 { RKDivider() }
            }
        }
    }
}

/// On this iPhone: what Rocket's AI may read or add on the phone (calendar, reminders, photos…), and notifications.
struct PhonePage: View {
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme
    @State private var on = PhoneGroup.on
    @State private var problem: String?
    @State private var notificationsOn = false

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                RKGroup {
                    ForEach(Array(PhoneGroup.allCases.enumerated()), id: \.element) { i, g in
                        HStack(spacing: 14) {
                            Image(systemName: g.icon).font(.system(size: 18)).foregroundStyle(t.text).frame(width: 26)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(g.title).tkFont(17).foregroundStyle(t.text)
                                Text(g.detail).tkFont(13).foregroundStyle(t.secondary).fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 8)
                            Toggle(g.title, isOn: Binding(get: { on.contains(g) }, set: { v in Task { await set(g, v) } }))
                                .labelsHidden().tint(.green)
                        }
                        .padding(.horizontal, 16).padding(.vertical, 8).frame(minHeight: 60)
                        if i < PhoneGroup.allCases.count - 1 { RKDivider() }
                    }
                }
                if let problem { Text(problem).tkFont(13).foregroundStyle(.orange).padding(.horizontal, 6) }
                RKFootnote("Rocket's AI asks you before it adds or changes anything here.")
                RKGroup {
                    Button {
                        if let u = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(u) }
                    } label: {
                        RKRow(icon: "bell.badge", title: "Notifications", subtitle: "Done and needs-you alerts", value: notificationsOn ? "On" : "Off", accessory: .external)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 8)
            }
            .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
        .pageHeader("On this iPhone", leading: .back)
        .task {
            let st = await UNUserNotificationCenter.current().notificationSettings()
            notificationsOn = st.authorizationStatus == .authorized || st.authorizationStatus == .provisional || model.demo
        }
    }

    private func set(_ g: PhoneGroup, _ v: Bool) async {
        problem = nil
        if v, !model.demo, !(await PhoneTools.requestAccess(g)) {
            problem = "iOS didn't give Rocket \(g.title) access. Turn it on in the iPhone's Settings › Rocket."
            return
        }
        var s = PhoneGroup.on
        if v { s.insert(g) } else { s.remove(g) }
        PhoneGroup.on = s
        on = s
    }
}

private struct OpenedID: Identifiable { var id: String }
extension Integration.Kind: Identifiable { public var id: String { rawValue } }

/// Supabase setup, opened from Settings: paste the token, connect, or get one from Supabase.
struct SupabasePage: View {
    var body: some View {
        ScrollView {
            SupabaseSection().padding(16)
        }
        .scrollIndicators(.hidden)
        .pageHeader("Supabase", leading: .back)
    }
}
