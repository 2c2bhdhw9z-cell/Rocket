import SwiftUI
import AuthenticationServices
import UIKit
import UniformTypeIdentifiers
import RocketCore

/// Add a connected tool (a remote tool server) or a web service. The key goes to E2B as a locked
/// secret, injected only for that site; rocket-data only records that there is one.
struct AddServiceSheet: View {
    let kind: Integration.Kind
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.dismiss) private var dismiss
    @State private var draft: Integration
    @State private var key = ""
    @State private var tools: [ServerTool]? = nil
    @State private var serverName: String?
    @State private var busy = false
    @State private var problem: String?
    @State private var useIn: Set<String> = []
    /// Connectors directory: search, category, and whether the manual address form is showing.
    @State private var query = ""
    @State private var category = "All"
    @State private var custom = false
    @State private var chosen: MCPPreset?
    private let demoChecked: Bool

    init(kind: Integration.Kind, demoChecked: Bool = false) {
        self.kind = kind
        self.demoChecked = demoChecked
        _draft = State(initialValue: Integration(kind: kind, name: demoChecked ? "Linear" : "", url: demoChecked ? "https://mcp.linear.app/mcp" : nil))
        if demoChecked {
            _tools = State(initialValue: [
                ServerTool(name: "list_issues", description: "List issues in a team", label: "List issues", pin: ""),
                ServerTool(name: "create_issue", description: "Create an issue", label: "Create an issue", pin: ""),
                ServerTool(name: "update_issue", description: "Change an issue", label: "Change an issue", pin: ""),
            ])
            _useIn = State(initialValue: ["club-scores"])
        }
    }

    private var address: Binding<String> {
        Binding(get: { (kind == .mcp ? draft.url : draft.baseUrl) ?? "" },
                set: { if kind == .mcp { draft.url = $0 } else { draft.baseUrl = $0 }; tools = nil; problem = nil })
    }
    private var checked: Bool { kind == .webapi || tools != nil }

    /// The searchable directory shows first for tools; the form shows for a picked connector, a custom one, or web services.
    private var browsing: Bool { kind == .mcp && !demoChecked && chosen == nil && !custom && tools == nil }

    var body: some View {
        let t = TK(scheme: appearance.palette.scheme ?? scheme, appearance: appearance)
        NavigationStack {
            Group {
                if browsing { directory(t) } else { form }
            }
            .navigationTitle(browsing ? "Connectors" : (kind == .mcp ? (custom && chosen == nil ? "Custom connector" : (chosen?.name ?? "Connect a tool")) : "Add a web service"))
            .tkOpaqueSheet()
            .navigationBarTitleDisplayMode(browsing ? .large : .inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if kind == .mcp, !browsing, !demoChecked, tools == nil || chosen != nil || custom {
                        Button {
                            chosen = nil; custom = false; tools = nil; problem = nil; key = ""
                            draft.name = ""; draft.url = nil
                        } label: { Label("Back", systemImage: "chevron.left") }
                    } else {
                        Button("Cancel") { dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if browsing { EmptyView() }
                    else if busy { ProgressView() }
                    else if checked { Button("Add") { Task { await add() } }.disabled(draft.name.trimmingCharacters(in: .whitespaces).isEmpty) }
                    else { Button("Check") { Task { await check() } }.disabled(address.wrappedValue.isEmpty) }
                }
            }
        }
        .preferredColorScheme(appearance.palette.scheme)
    }

    @Environment(\.colorScheme) private var scheme

    private var form: some View {
            Form {
                Section {
                    TextField("Name", text: $draft.name)
                    TextField(kind == .mcp ? "Server address (https://…)" : "Address the service's API starts with", text: address)
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    if kind == .webapi {
                        TextField("Docs link (optional)", text: Binding(get: { draft.docsUrl ?? "" }, set: { draft.docsUrl = $0.isEmpty ? nil : $0 }))
                            .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    }
                } footer: {
                    Text(kind == .mcp ? "Paste the address the service gives for connecting AI tools. Rocket asks before any tool that changes things." :
                            "Rocket can read from it freely and asks you before anything that changes data.")
                }
                Section {
                    if kind == .mcp {
                        Button("Sign in") {
                            Task { await signInMCP() }
                        }
                        .disabled((draft.url ?? "").isEmpty)
                    }
                    SecureField("Key (optional)", text: $key).textInputAutocapitalization(.never).autocorrectionDisabled()
                    DisclosureGroup("How the key is sent") {
                        TextField("Header", text: $draft.keyHeader).textInputAutocapitalization(.never).autocorrectionDisabled()
                        TextField("Before the key", text: $draft.keyPrefix).textInputAutocapitalization(.never).autocorrectionDisabled()
                    }
                } footer: {
                    Text("The key is locked away for your build computer and only ever sent to \(draft.host ?? "this site"). Rocket can't read it back.")
                }
                .disabled(tools != nil)
                if let tools {
                    Section("\(serverName ?? draft.name) offers \(tools.count) tool\(tools.count == 1 ? "" : "s")") {
                        ForEach(tools) { t in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(t.label).tkFont(15, weight: .medium)
                                if !t.description.isEmpty { Text(t.description).tkFont(12).foregroundStyle(.secondary).lineLimit(2) }
                            }
                        }
                    }
                }
                if checked {
                    Section("Use it in") {
                        if model.projects.visible.isEmpty { Text("No projects yet. You can turn it on for a project later.").foregroundStyle(.secondary) }
                        ForEach(model.projects.visible) { p in
                            Toggle(p.name, isOn: Binding(get: { useIn.contains(p.slug) }, set: { if $0 { useIn.insert(p.slug) } else { useIn.remove(p.slug) } }))
                        }
                    }
                }
                if let problem {
                    Section { Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange).tkFont(14) }
                }
            }
    }

    // MARK: Connectors directory

    private var visiblePresets: [MCPPreset] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return MCPPreset.readyMade.filter { p in
            (category == "All" || p.category == category) && (q.isEmpty || p.name.lowercased().contains(q) || p.about.lowercased().contains(q))
        }
    }

    private func isConnected(_ p: MCPPreset) -> Bool {
        let host = URL(string: p.url)?.host
        return model.integrations.items.contains { $0.kind == .mcp && ($0.url == p.url || ($0.name == p.name && $0.host == host)) }
    }

    private func directory(_ t: TK) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").font(.system(size: 15, weight: .medium)).foregroundStyle(t.secondary)
                    TextField("Search connectors", text: $query)
                        .tkFont(16).foregroundStyle(t.text).autocorrectionDisabled().textInputAutocapitalization(.never)
                    if !query.isEmpty {
                        Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(t.tertiary) }
                            .buttonStyle(.plain).accessibilityLabel("Clear search")
                    }
                }
                .padding(.horizontal, 14).frame(minHeight: 44)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(t.raised))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(t.hairline))

                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(MCPPreset.categories, id: \.self) { c in
                            let on = c == category
                            Button { withAnimation(.snappy) { category = c } } label: {
                                Text(c).tkFont(14, weight: on ? .semibold : .medium)
                                    .foregroundStyle(on ? t.page : t.text)
                                    .padding(.horizontal, 14).frame(minHeight: 34)
                                    .background(Capsule().fill(on ? t.text : t.raised))
                                    .overlay(Capsule().strokeBorder(on ? Color.clear : t.hairline))
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .scrollIndicators(.hidden)
                .padding(.horizontal, -16)

                let list = visiblePresets
                if list.isEmpty {
                    Text("No connectors match “\(query)”.")
                        .tkFont(14).foregroundStyle(t.secondary).frame(maxWidth: .infinity).padding(.vertical, 28)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(list.enumerated()), id: \.element.id) { i, p in
                            connectorRow(t, p)
                            if i < list.count - 1 { Rectangle().fill(t.hairline).frame(height: 1).padding(.leading, 70) }
                        }
                    }
                    .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(t.raised))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(t.hairline))
                }

                Button { custom = true; draft.name = ""; draft.url = nil; problem = nil } label: {
                    HStack(spacing: 14) {
                        badge(t, "link")
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Add custom connector").tkFont(15, weight: .medium).foregroundStyle(t.text)
                            Text("Use any tool server by its address.").tkFont(12).foregroundStyle(t.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").tkFont(12, weight: .semibold).foregroundStyle(t.tertiary)
                    }
                    .padding(.horizontal, 16).frame(minHeight: 64).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(t.raised))
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(t.hairline))

                Text("Rocket asks before any tool that changes things.")
                    .tkFont(12).foregroundStyle(t.secondary).padding(.horizontal, 4)
            }
            .padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
    }

    private func badge(_ t: TK, _ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 18, weight: .medium))
            .foregroundStyle(t.text)
            .frame(width: 40, height: 40)
            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(t.text.opacity(t.dark ? 0.08 : 0.05)))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(t.hairline))
    }

    private func connectorRow(_ t: TK, _ p: MCPPreset) -> some View {
        let connected = isConnected(p)
        return Button {
            guard !connected else { return }
            draft.name = p.name
            draft.url = p.url
            problem = nil
            chosen = p
            Task { await check() }
        } label: {
            HStack(spacing: 14) {
                badge(t, p.symbol)
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.name).tkFont(15, weight: .medium).foregroundStyle(t.text).lineLimit(1)
                    Text(p.about).tkFont(12).foregroundStyle(t.secondary).lineLimit(1)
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
                        .padding(.horizontal, 13).frame(minHeight: 30)
                        .background(Capsule().fill(t.text.opacity(t.dark ? 0.12 : 0.07)))
                }
            }
            .padding(.horizontal, 16).frame(minHeight: 64).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(connected ? "\(p.name), connected" : "Connect \(p.name)")
    }

    private func check() async {
        if let bad = IntegrationCheck.check(url: address.wrappedValue) { problem = bad; return }
        busy = true; problem = nil
        defer { busy = false }
        do {
            let r = try await model.checkServer(draft, key: key)
            tools = r.tools
            serverName = r.server
            if draft.name.isEmpty { draft.name = r.server ?? draft.host ?? "Tool" }
        } catch let f as FriendlyError { problem = f.message } catch { problem = error.localizedDescription }
    }

    /// An address a tool or its sign-in server gave: a bad one is a plain error, never a crash.
    private static func address(_ s: String) throws -> URL {
        guard let u = URL(string: s), u.scheme != nil, u.host != nil else { throw FriendlyError("That tool gave an address Rocket can't open.") }
        return u
    }

    @MainActor
    private func signInMCP() async {
        problem = nil
        guard let raw = draft.url, !raw.isEmpty else { problem = "Paste the tool's address first."; return }
        do {
            let resource = try MCPOAuth.canonicalResource(raw)
            let transport = URLSessionTransport()
            var metaURL: String?
            // Try a 401 to get resource_metadata, then the well-known URLs.
            do {
                let probe = try await transport.send(URLRequest(url: try Self.address(resource)))
                if probe.status == 401 { metaURL = MCPOAuth.parseWWWAuthenticate(probe.header("www-authenticate") ?? "") }
            } catch { /* fall back to well-known */ }
            var prm: MCPOAuth.ResourceMetadata?
            var last: Error?
            for u in (metaURL.map { [$0] } ?? []) + MCPOAuth.protectedResourceURLs(for: resource) {
                if let err = URLSafety.check(u) { last = err; continue }
                do {
                    let r = try await transport.send(URLRequest(url: try Self.address(u)))
                    if r.ok { prm = try MCPOAuth.parseResourceMetadata(resource: resource, data: r.body); break }
                } catch { last = error }
            }
            guard let prm else { throw last ?? FriendlyError("Couldn't find how to sign in to that tool.") }
            var server: MCPOAuth.ServerMetadata?
            for iss in prm.authorizationServers {
                for u in try MCPOAuth.authorizationServerMetadataURLs(issuer: iss) {
                    do {
                        let r = try await transport.send(URLRequest(url: try Self.address(u)))
                        if r.ok { server = try MCPOAuth.parseServerMetadata(issuer: iss, data: r.body); break }
                    } catch { last = error }
                }
                if server != nil { break }
            }
            guard let server else { throw last ?? FriendlyError("Couldn't find that tool's sign-in server.") }
            let clientId = "rocket"
            let req = try MCPOAuth.authorizationRequest(resource: resource, server: server, clientId: clientId, scopes: prm.scopesSupported)
            let redirect = try await Self.authSession(url: req.authorizationURL)
            if let errDesc = MCPOAuth.queryItem(redirect, "error") { throw FriendlyError(errDesc) }
            try MCPOAuth.checkIss(expected: req.issuer, iss: MCPOAuth.queryItem(redirect, "iss"), advertised: server.issParameterSupported)
            guard MCPOAuth.queryItem(redirect, "state") == req.state else { throw FriendlyError("The sign-in reply didn't match this request.") }
            guard let code = MCPOAuth.queryItem(redirect, "code") else { throw FriendlyError("The sign-in reply had no code.") }
            var tokenReq = URLRequest(url: try Self.address(req.tokenEndpoint))
            tokenReq.httpMethod = "POST"
            tokenReq.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            tokenReq.httpBody = Data(MCPOAuth.tokenBody(code: code, request: req).utf8)
            let tr = try await transport.send(tokenReq)
            let tokens = try MCPOAuth.parseTokens(data: tr.body)
            key = tokens.accessToken
            if let refresh = tokens.refreshToken, !refresh.isEmpty {
                Keychain.set(refresh, account: "int.\(draft.id).refresh")
            }
        } catch let f as FriendlyError { problem = f.message } catch { problem = error.localizedDescription }
    }

    @MainActor
    private static func authSession(url: URL) async throws -> URL {
        try await withCheckedThrowingContinuation { cont in
            let session = ASWebAuthenticationSession(url: url, callbackURLScheme: MCPOAuth.callbackScheme) { callback, err in
                heldAuthSession = nil
                if let callback { cont.resume(returning: callback) }
                else { cont.resume(throwing: err ?? FriendlyError("Sign-in was cancelled.")) }
            }
            session.prefersEphemeralWebBrowserSession = true
            session.presentationContextProvider = authPresenter
            heldAuthSession = session
            let started = session.start()
            if !started {
                heldAuthSession = nil
                cont.resume(throwing: FriendlyError("Couldn't open the sign-in page."))
            }
        }
    }

    private static var heldAuthSession: ASWebAuthenticationSession?
    private static let authPresenter = MCPAuthPresenter()

    private func add() async {
        if let bad = IntegrationCheck.check(url: address.wrappedValue) { problem = bad; return }
        busy = true; problem = nil
        defer { busy = false }
        var item = draft
        item.name = item.name.trimmingCharacters(in: .whitespaces)
        item.projects = useIn.sorted()
        do {
            try await model.saveIntegration(item, key: key, tools: tools ?? [])
            dismiss()
        } catch let f as FriendlyError { problem = f.message } catch { problem = error.localizedDescription }
    }
}

/// One connected tool or web service: where it's used, and removing it.
struct IntegrationDetailSheet: View {
    let id: String
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.dismiss) private var dismiss
    @State private var confirmRemove = false

    var body: some View {
        NavigationStack {
            if let item = model.integrations.items.first(where: { $0.id == id }) {
                Form {
                    Section {
                        LabeledContent("Address", value: item.host ?? "")
                        LabeledContent("Key", value: item.hasKey ? "Locked away" : "None")
                        if item.kind == .mcp { LabeledContent("Tools", value: "\(item.pins.count)") }
                        if let d = item.docsUrl, let u = URL(string: d) { Link("Open the docs", destination: u) }
                    }
                    Section("Use it in") {
                        ForEach(model.projects.visible) { p in
                            Toggle(p.name, isOn: Binding(get: { item.projects.contains(p.slug) },
                                                         set: { on in Task { await model.setIntegration(id, project: p.slug, on: on) } }))
                        }
                    }
                    Section {
                        Button("Remove \(item.name)", role: .destructive) { confirmRemove = true }
                    }
                }
                .navigationTitle(item.name)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
                .confirmationDialog("Remove \(item.name)?", isPresented: $confirmRemove, titleVisibility: .visible) {
                    Button("Remove", role: .destructive) { Task { await model.removeIntegration(id); dismiss() } }
                } message: { Text("Your apps stop being able to use it.") }
            }
        }
    }
}

/// Add a skill from a GitHub link or from Files (a folder, a .zip or a SKILL.md). The build computer
/// reads it first and shows what it found; nothing is added until you approve that exact version.
struct AddSkillSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var link = ""
    @State private var source: SkillSource?
    @State private var review: SkillReview?
    @State private var busy = false
    @State private var problem: String?
    @State private var picking = false
    @State private var scope = "global"
    @State private var showSearch: Bool
    /// "Make a skill from this chat": the project whose open chat the AI drafts a SKILL.md from.
    var draftFrom: String?
    @State private var drafting = false

    init(demoReview: Bool = false, demoSearch: Bool = false, draftFrom: String? = nil) {
        self.draftFrom = draftFrom
        if let draftFrom { _scope = State(initialValue: draftFrom) }
        _showSearch = State(initialValue: demoSearch)
        if demoReview {
            _link = State(initialValue: "https://github.com/acme/skills/tree/main/pdf-reports")
            _review = State(initialValue: SkillReview(name: "pdf-reports", description: "Make printable PDF reports from app data.", hasScripts: true,
                                                      warnings: [], verdict: "works", reasons: [], pin: ""))
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                if draftFrom != nil {
                    Section {
                        if drafting { HStack(spacing: 10) { ProgressView(); Text("Drafting a skill from this chat…").tkFont(14).foregroundStyle(.secondary) } }
                        else if case .files(let f) = source, let md = f["SKILL.md"].flatMap({ String(data: $0, encoding: .utf8) }) {
                            Text(md).font(.footnote.monospaced()).lineLimit(14)
                        }
                    } header: { Text("Drafted from this chat") } footer: {
                        Text("Rocket wrote this from what you settled on in the chat. It's checked like any other skill before it's added.")
                    }
                } else {
                Section {
                    NavigationLink { SkillSearchView { h in await pick(h) } } label: {
                        Label("Search skills.sh", systemImage: "magnifyingglass")
                    }
                    .disabled(busy)
                } footer: {
                    Text("Find a skill in the public skills.sh directory. Rocket reads it before anything is added.")
                }
                Section {
                    TextField("github.com link to a skill folder", text: $link)
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                        .onSubmit { Task { await read(.github(link)) } }
                    Button { Task { await read(.github(link)) } } label: { Label("Read it", systemImage: "text.magnifyingglass") }
                        .disabled(!link.hasPrefix("https://github.com/") || busy)
                    Button { picking = true } label: { Label("Pick from Files", systemImage: "folder") }.disabled(busy)
                } footer: {
                    Text("A skill is a folder with a SKILL.md that teaches Rocket how to do something. Pick the folder, a .zip of it, or just the SKILL.md.")
                }
                }
                if let r = review {
                    Section("What's in it") {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(r.name).tkFont(16, weight: .semibold)
                            Text(r.description).tkFont(13).foregroundStyle(.secondary)
                        }
                        if r.hasScripts { Label("It includes scripts. They only run on your build computer.", systemImage: "terminal").tkFont(13) }
                        if r.verdict == "cannot" {
                            Label(r.reasons.first ?? "Rocket can't use this skill.", systemImage: "xmark.octagon.fill").foregroundStyle(.red).tkFont(13)
                        } else if r.verdict == "partly" {
                            ForEach(r.reasons, id: \.self) { Label($0, systemImage: "exclamationmark.circle").foregroundStyle(.orange).tkFont(13) }
                        }
                        ForEach(r.warnings, id: \.self) { Label($0, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange).tkFont(13) }
                    }
                    Section("Add it to") {
                        Picker("Add it to", selection: $scope) {
                            Text("Every project").tag("global")
                            ForEach(model.projects.visible) { Text($0.name).tag($0.slug) }
                        }
                        .pickerStyle(.inline).labelsHidden()
                    }
                }
                if let problem {
                    Section { Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange).tkFont(14) }
                }
                if review == nil, !busy, draftFrom == nil {
                    Section { Text("Add turns on once Rocket has read a skill. Search skills.sh, paste a GitHub link, or pick one from Files.").tkFont(13).foregroundStyle(.secondary) }
                } else if busy, review == nil {
                    Section { HStack(spacing: 10) { ProgressView(); Text("Reading the skill…").tkFont(14).foregroundStyle(.secondary) } }
                }
            }
            .navigationTitle(draftFrom == nil ? "Add a skill" : "Skill from this chat")
            .task { await draft() }
            .tkOpaqueSheet()
            .navigationDestination(isPresented: $showSearch) { SkillSearchView(demo: true) { _ in } }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if busy { ProgressView() }
                    else { Button("Add") { Task { await install() } }.disabled(review == nil || review?.verdict == "cannot") }
                }
            }
            .fileImporter(isPresented: $picking, allowedContentTypes: [.folder, .item]) { result in
                guard case .success(let url) = result else { return }
                do { let s = try Self.load(url); Task { await read(s) } } catch { problem = "Rocket couldn't open that." }
            }
        }
    }

    private static func load(_ url: URL) throws -> SkillSource {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        if url.pathExtension.lowercased() == "zip" { return .zip(try Data(contentsOf: url)) }
        var isDir: ObjCBool = false
        _ = FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir)
        if !isDir.boolValue { return .files(["SKILL.md": try Data(contentsOf: url)]) }
        var files: [String: Data] = [:]
        let base = url.standardizedFileURL.path
        let e = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles])
        while let f = e?.nextObject() as? URL, files.count < 200 {
            guard (try? f.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { continue }
            let rel = String(f.standardizedFileURL.path.dropFirst(base.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            files[rel] = try Data(contentsOf: f)
        }
        return .files(files)
    }

    /// skills.sh only knows owner/repo and the skill's name: find its folder, then review it as usual.
    private func pick(_ h: SkillsDirectory.Hit) async {
        guard let api = model.api else { problem = "Sign in to GitHub first."; return }
        busy = true; problem = nil
        do {
            link = try await api.skillFolderLink(h)
            busy = false
            await read(.github(link))
        } catch let f as FriendlyError { busy = false; problem = f.message } catch { busy = false; problem = error.localizedDescription }
    }

    private func draft() async {
        guard let slug = draftFrom, source == nil, !drafting else { return }
        drafting = true; problem = nil
        do {
            let md = try await model.draftSkill(slug)
            drafting = false
            let s = SkillSource.files(["SKILL.md": Data(md.utf8)])
            source = s
            if model.demo {
                review = SkillReview(name: "score-tables", description: "Lay out league tables the way this chat settled on.", hasScripts: false,
                                     warnings: [], verdict: "works", reasons: [], pin: "")
            } else { await read(s) }
        } catch let f as FriendlyError { drafting = false; problem = f.message } catch { drafting = false; problem = error.localizedDescription }
    }

    private func read(_ s: SkillSource) async {
        busy = true; problem = nil; review = nil
        defer { busy = false }
        do { review = try await model.reviewSkill(s); source = s }
        catch let f as FriendlyError { problem = f.message } catch { problem = error.localizedDescription }
    }

    private func install() async {
        guard let review, let source else { return }
        busy = true; problem = nil
        defer { busy = false }
        do {
            try await model.installSkill(source, review: review, slug: scope == "global" ? nil : scope)
            dismiss()
        } catch let f as FriendlyError { problem = f.message } catch { problem = error.localizedDescription }
    }
}


/// Gives the system sign-in sheet a window to present from.
final class MCPAuthPresenter: NSObject, ASWebAuthenticationPresentationContextProviding {
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.flatMap(\.windows).first { $0.isKeyWindow } ?? scenes.flatMap(\.windows).first ?? ASPresentationAnchor()
    }
}
