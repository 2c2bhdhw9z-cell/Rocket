import SwiftUI
import UserNotifications
import RocketCore

/// Connectors on their own, from the + menu in any message box.
struct ConnectorsSheet: View {
    var body: some View {
        IntegrationsView(closes: true)
            .tkSheet()
            .presentationDetents([.large])
    }
}

/// Connectors: the services Rocket's AI can use. The list is Fly.io's connector catalog, read by Rocket's computer.
/// Connect opens Fly.io's page for that service once (sign in or paste its key there); the key stays with Fly.io and
/// Rocket's computer calls the service through Fly's gateway.
struct IntegrationsView: View {
    /// Opened on its own from the + menu: a close button instead of back.
    var closes = false
    @Environment(AppModel.self) private var model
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
        RKForm {
            if let c = model.flyCatalog {
                RKSearch(prompt: "Search connectors", text: $query)
                kinds(c)
                if category == nil, query.isEmpty, !c.yourServices.isEmpty {
                    TKCaps("Connected")
                    RKGroup {
                        ForEach(Array(c.yourServices.enumerated()), id: \.element.id) { i, conn in
                            if i > 0 { RKDivider(inset: 70) }
                            Button { opened = conn } label: {
                                ServiceRow(key: conn.provider, name: conn.name, about: conn.account.map { "Connected as \($0)" } ?? "Connected", logo: conn.logo)
                            }
                        }
                    }
                }
                let list = c.services(category: category, query: query)
                TKCaps(category.map(FlyCatalog.title(category:)) ?? (query.isEmpty ? "All connectors" : "Results"))
                if list.isEmpty {
                    PageNote(text: "No connectors match “\(query)”.").frame(height: 140)
                } else {
                    RKGroup {
                        ForEach(Array(list.enumerated()), id: \.element.id) { i, s in
                            if i > 0 { RKDivider(inset: 70) }
                            row(s, connected: c.isConnected(s.provider))
                        }
                    }
                }
                RKFootnote("You sign in to each service on Fly.io's page, once. The key stays there; Rocket never holds it. Rocket's AI can use a connected service in every app, and asks you before sending, buying, deleting or changing anything outside it.")
            } else if let p = model.flyProblem {
                EmptyStateCard(icon: "plug", title: "No connectors right now", text: p) {
                    Button { loading = true; Task { await model.loadFly(); loading = false } } label: { if loading { ProgressView() } else { Text("Try again") } }
                        .buttonStyle(CompactCapsuleStyle())
                }
            } else {
                PageNote()
            }
            if !model.integrations.items.isEmpty { older }
        }
        .buttonStyle(.plain)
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

    /// The kinds of service, side by side.
    private func kinds(_ c: FlyCatalog) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                chip("All", on: category == nil) { category = nil }
                ForEach(c.serviceCategories, id: \.self) { k in
                    chip(FlyCatalog.title(category: k), on: category == k) { category = k }
                }
            }
            .padding(.horizontal, 16)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -16)
    }

    private func chip(_ title: String, on: Bool, _ action: @escaping () -> Void) -> some View {
        Button { withAnimation(.snappy) { action() } } label: { Text(title) }
            .buttonStyle(PillButtonStyle(prominent: on))
            .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func row(_ s: FlyConnector, connected: Bool) -> some View {
        Button {
            if connected, let c = model.flyCatalog?.connections(for: s.provider).first { opened = c; return }
            guard let raw = s.setupUrl, let u = URL(string: raw) else { return }
            awaitingReturn = true
            openURL(u)
        } label: { ServiceRow(key: s.provider, name: s.name, about: connected ? "Connected" : s.description, action: connected ? nil : "Connect") }
            .accessibilityLabel(connected ? "\(s.name), connected" : "Connect \(s.name)")
    }

    /// Tool servers and web services added in older versions of Rocket (before Fly.io connectors).
    private var older: some View {
        VStack(alignment: .leading, spacing: 9) {
            TKCaps("Added in Rocket")
            RKGroup {
                ForEach(Array(model.integrations.items.enumerated()), id: \.element.id) { i, item in
                    if i > 0 { RKDivider() }
                    Button { openedOld = item.id } label: {
                        RKRow(icon: item.kind == .mcp ? "computer" : "globe", title: item.name, subtitle: item.host,
                              value: item.projects.isEmpty ? "Not in use" : "In \(item.projects.count) app\(item.projects.count == 1 ? "" : "s")")
                    }
                }
            }
        }
    }
}

/// One service you connected: who it's connected as, what Rocket does with it, and where to manage it.
struct FlyConnectionSheet: View {
    let connection: FlyConnection
    @Environment(\.openURL) private var openURL

    var body: some View {
        RKForm {
            VStack(spacing: 10) {
                ConnectorLogo(provider: connection.provider, name: connection.name, size: 72, logo: connection.logo)
                Text(connection.account.map { "Connected as \($0)" } ?? "Connected").tkFont(16).foregroundStyle(Color.soft)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 10)
            Text(connection.ai
                 ? "Its models are in your model list. Pick one there and Rocket runs on it."
                 : "Rocket's AI can use \(connection.name) in every app. It asks you before sending, buying, deleting or changing anything outside your app.")
                .tkFont(17).foregroundStyle(Color.ink).fixedSize(horizontal: false, vertical: true)
                .card()
            if let m = connection.manageUrl, let u = URL(string: m) {
                Button("Manage or remove on Fly.io") { openURL(u) }.buttonStyle(SecondaryButtonStyle())
            }
            RKFootnote("The key stays with Fly.io. Rocket never holds it.")
        }
        .pageHeader(connection.name)
        .tkSheet()
        .fitSheet()
    }
}

/// Skills: what Rocket's AI knows how to do. Add one, and see yours and the built-in ones.
struct SkillsPage: View {
    @Environment(AppModel.self) private var model
    @State private var adding = false

    var body: some View {
        let yours = model.skills.filter { $0.scope != "builtin" }
        let builtin = model.skills.filter { $0.scope == "builtin" }
        RKForm {
            RKGroup {
                Button { adding = true } label: { RKRow(icon: "plus", title: "Add a skill") }.buttonStyle(.plain)
            }
            if !yours.isEmpty { TKCaps("Yours"); list(yours) }
            if !builtin.isEmpty { TKCaps("Built in"); list(builtin) }
            RKFootnote("Every skill is on in every app. Tap an app's name at the top to switch one off there.")
        }
        .pageHeader("Skills", leading: .back)
        .task { await model.loadSkills(nil) }
        .task {
            // For the pictures of every screen.
            guard ["integrations-add-skill", "integrations-skill-search"].contains(LaunchOptions.screen ?? "") else { return }
            try? await Task.sleep(for: .seconds(1))
            adding = true
        }
        .sheet(isPresented: $adding, onDismiss: { Task { await model.loadSkills(nil) } }) {
            AddSkillSheet(demoReview: model.demo && LaunchOptions.screen == "integrations-add-skill", demoSearch: model.demo && LaunchOptions.screen == "integrations-skill-search")
        }
    }

    private func list(_ skills: [SkillInfo]) -> some View {
        RKGroup {
            ForEach(Array(skills.enumerated()), id: \.element.id) { i, s in
                if i > 0 { RKDivider() }
                RKRow(icon: s.scope == "builtin" ? "skill" : "person", title: s.name, subtitle: s.description,
                      value: s.scope == "builtin" || s.scope == "global" ? nil : model.project(s.scope)?.name ?? s.scope.capitalized, accessory: .plain)
            }
        }
    }
}

/// On this iPhone: what Rocket's AI may read or add here (calendar, reminders, photos…).
struct PhonePage: View {
    @Environment(AppModel.self) private var model
    @State private var on = PhoneGroup.on
    @State private var problem: String?

    var body: some View {
        RKForm {
            RKSection {
                ForEach(PhoneGroup.allCases, id: \.self) { g in
                    HStack(spacing: 14) {
                        Image(ic: g.icon).icon(24).foregroundStyle(Color.soft)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(g.title)
                            Text(g.detail).tkFont(14.5).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 8)
                        Toggle(g.title, isOn: Binding(get: { on.contains(g) }, set: { v in Task { await set(g, v) } })).labelsHidden()
                    }
                }
            } footer: { Text("Rocket's AI asks you before it adds or changes anything here.") }
            if let problem { QuietNote(text: problem).padding(.horizontal, 6) }
        }
        .pageHeader("On this iPhone", leading: .back)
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
