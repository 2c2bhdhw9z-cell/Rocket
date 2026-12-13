import SwiftUI
import UniformTypeIdentifiers
import RocketCore

struct HomeView: View {
    @Binding var path: NavigationPath
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme
    @State private var renaming: Project?
    @State private var newName = ""
    @State private var deleting: Project?
    @State private var importing = ["home-import", "home-import-github"].contains(LaunchOptions.screen ?? "")
    @State private var settings = LaunchOptions.screen?.hasPrefix("settings") == true
    @State private var prompt = ""
    @State private var attachments: [Attachment] = []
    @State private var creating = false

    @State private var current: String?
    @State private var searching = false

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        let list = model.projects.visible.filter(\.pinned) + model.projects.visible.filter { !$0.pinned }
        let shown = list.first { $0.slug == current } ?? list.first
        VStack(spacing: 0) {
            topBar(t, list)
                .padding(.horizontal, 16).padding(.top, 4)
            warnings.padding(.horizontal, 20)
            if list.isEmpty {
                Spacer()
                VStack(spacing: 10) {
                    Text("Your apps live here").tkFont(26, weight: .bold)
                    Text("Describe one below. Rocket plans it, builds it and keeps it on your GitHub.")
                        .tkFont(16).foregroundStyle(t.secondary).multilineTextAlignment(.center)
                }
                .padding(.horizontal, 40)
                Spacer()
            } else {
                GeometryReader { g in
                    let cardW = max(120, min(g.size.width * 0.6, (g.size.height - 150) * 390 / 844))
                    VStack(spacing: 0) {
                        ScrollView(.horizontal) {
                            LazyHStack(spacing: 16) {
                                ForEach(list) { p in
                                    Button { path.append(p) } label: {
                                        SitePreview(project: p, width: cardW, radius: cardW * 0.135)
                                            .shadow(color: .black.opacity(t.dark ? 0.55 : 0.18), radius: 28, y: 18)
                                    }
                                    .buttonStyle(.plain)
                                    .contextMenu { projectMenu(p) }
                                    .accessibilityLabel("Open \(p.name)")
                                    .scrollTransition(.interactive, axis: .horizontal) { c, phase in
                                        c.scaleEffect(phase.isIdentity ? 1 : 0.88)
                                            .opacity(phase.isIdentity ? 1 : (t.dark ? 0.5 : 0.75))
                                    }
                                    .id(p.slug)
                                }
                            }
                            .scrollTargetLayout()
                            .padding(.vertical, 26)
                        }
                        .contentMargins(.horizontal, (g.size.width - cardW) / 2, for: .scrollContent)
                        .scrollTargetBehavior(.viewAligned)
                        .scrollPosition(id: $current)
                        .scrollIndicators(.hidden)
                        .scrollClipDisabled()
                        .frame(height: cardW * 844 / 390 + 52)
                        if let shown { caption(t, shown, list) }
                        Spacer(minLength: 0)
                    }
                    .frame(width: g.size.width)
                }
            }
        }
        .safeAreaBar(edge: .bottom) {
            Composer(draft: $prompt, attachments: $attachments, placeholder: "Describe a new app", canSend: !creating) { Task { await make() } }
                .overlay { if creating { ProgressView().controlSize(.large) } }
                .padding(.horizontal, 14).padding(.bottom, 6)
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $searching) {
            ProjectSearchSheet(projects: list, open: { p in searching = false; path.append(p) }, bringIn: { searching = false; importing = true })
        }
        .sheet(isPresented: $importing) {
            ImportSheet { p in importing = false; path.append(p) }
        }
        .sheet(isPresented: $settings) { SettingsSheet().preferredColorScheme(appearance.palette.scheme) }
        .alert("Rename project", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $newName)
            Button("Save") { if let r = renaming { model.rename(r, to: newName) }; renaming = nil }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
        .confirmationDialog(deleting.map { "Delete “\($0.name)”?" } ?? "", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button("Delete project", role: .destructive) { if let p = deleting { model.delete(p) }; deleting = nil }
            Button("Cancel", role: .cancel) { deleting = nil }
        } message: {
            Text("Its chats, roadmap and Canvas are removed from Rocket. The app's own GitHub repository is archived, not deleted, so the code is never lost.")
        }
        .onAppear(perform: openDemoScreen)
        .task {
            await model.loadKeyBalance()
            await model.dailySpendCheck()
            await model.refreshE2BCredit()
        }
        .onChange(of: model.openRequest) { _, slug in
            guard let slug, let p = model.projects.projects.first(where: { $0.slug == slug }) else { return }
            model.openRequest = nil
            path = NavigationPath()
            path.append(p)
        }
    }

    @ViewBuilder private var warnings: some View {
        if let warning = model.keyBalance?.warning() {
            Button { settings = true } label: {
                Label(warning, systemImage: "key.fill")
                    .tkFont(13).foregroundStyle(.orange)
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }
            .buttonStyle(.plain)
            .padding(.top, 6).padding(.bottom, 4).padding(.horizontal, 4)
        }
        ForEach([model.e2bCredit.warning, model.spendGap].compactMap { $0 }, id: \.self) { w in
            Button { settings = true } label: {
                Label(w, systemImage: "exclamationmark.circle")
                    .tkFont(13).foregroundStyle(.orange)
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }
            .buttonStyle(.plain)
            .padding(.top, 6).padding(.bottom, 4).padding(.horizontal, 4)
        }
        CertificateBanner().padding(.top, 6).padding(.bottom, 4)
    }

    /// Settings, the app that's building (with how far it is) and search, in glass.
    @ViewBuilder private func topBar(_ t: TK, _ list: [Project]) -> some View {
        HStack(spacing: 10) {
            GlassCircle(systemName: "gearshape", size: 46, label: "Settings") { settings = true }
                .accessibilityIdentifier("settingsButton")
            Spacer(minLength: 0)
            if let b = list.first(where: { model.buildComputer.isBuilding($0.slug) }) {
                Button { path.append(b) } label: { BuildingPill(project: b) }
                    .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
            GlassCircle(systemName: "magnifyingglass", size: 46, label: "Find an app") { searching = true }
        }
    }

    /// The app in the middle: its name, whether it's live or building, and which page this is.
    @ViewBuilder private func caption(_ t: TK, _ p: Project, _ list: [Project]) -> some View {
        let running = model.buildComputer.isBuilding(p.slug)
        let live = model.published[p.slug] != nil
        let versions = (model.threads[p.slug] ?? []).filter { $0.commitSha != nil }.count
        VStack(spacing: 6) {
            Text(p.name).tkFont(26, weight: .bold).foregroundStyle(t.text).lineLimit(1)
            HStack(spacing: 7) {
                if running {
                    ProgressView().controlSize(.mini)
                    Text(buildPercent(p.slug, model).map { "Building · \($0)%" } ?? "Building…")
                } else {
                    if live { Circle().fill(Color.green).frame(width: 7, height: 7) }
                    Text(([live ? "Live" : nil, versions > 0 ? "version \(versions)" : nil, "edited \(shortAgo(p.updatedAt))"] as [String?])
                        .compactMap { $0 }.joined(separator: " · ").capitalizedFirst)
                }
            }
            .tkFont(15).foregroundStyle(t.secondary)
            if list.count > 1 {
                HStack(spacing: 7) {
                    ForEach(list.prefix(8)) { q in
                        Capsule().fill(q.slug == p.slug ? t.text : t.text.opacity(0.25))
                            .frame(width: q.slug == p.slug ? 18 : 7, height: 7)
                    }
                }
                .padding(.top, 10)
                .animation(.snappy, value: p.slug)
                .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 24)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func projectMenu(_ p: Project) -> some View {
        Button { path.append(p) } label: { Label("Open", systemImage: "arrow.up.right") }
        Button { model.togglePin(p) } label: { Label(p.pinned ? "Unpin" : "Pin", systemImage: "pin") }
        Button { newName = p.name; renaming = p } label: { Label("Rename", systemImage: "pencil") }
        Button(role: .destructive) { deleting = p } label: { Label("Delete", systemImage: "trash") }
    }

    /// Same as New chat: the project is made at once and the request goes to the build computer.
    private func make() async {
        let text = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        creating = true
        defer { creating = false }
        let photos = attachments.photos, files = attachments.files
        if let p = await model.createProject(name: HomeView.name(from: text), mode: .quick, firstMessage: model.demo ? text : nil) {
            prompt = ""
            attachments = []
            path.append(p)
            if !model.demo { Task { await model.sendChat(text, slug: p.slug, milestoneId: nil, images: photos, files: files) } }
        }
    }

    /// A short project name from the first words of the request; rename any time.
    static func name(from text: String) -> String {
        let stop: Set<String> = ["a", "an", "the", "make", "build", "create", "me", "app", "for", "my", "to", "that", "i", "want", "please"]
        let words = text.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        let keep = words.filter { !stop.contains($0.lowercased()) }.prefix(3)
        let name = (keep.isEmpty ? words.prefix(3) : keep).map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")
        return name.isEmpty ? "New app" : name
    }

    private func openDemoScreen() {
        guard model.demo, path.isEmpty, let s = LaunchOptions.screen, s.hasPrefix("workspace") || s.hasPrefix("roadmap"),
              let p = model.projects.visible.first else { return }
        path.append(p)
    }
}

/// "Club Scores is building · 62%" in glass, at the top of Home.
struct BuildingPill: View {
    var project: Project
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        let pct = buildPercent(project.slug, model)
        HStack(spacing: 9) {
            if let pct { ProgressRing(fraction: Double(pct) / 100, size: 20) } else { ProgressView().controlSize(.small) }
            (Text(project.name).fontWeight(.semibold).foregroundStyle(t.text) + Text(" is building").foregroundStyle(t.secondary))
                .lineLimit(1)
            if let pct { Text("\(pct)%").fontWeight(.semibold).monospacedDigit().foregroundStyle(t.text) }
        }
        .tkFont(14)
        .padding(.horizontal, 16).frame(height: 46)
        .rocketGlass(Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("buildingPill")
    }
}

/// A thin progress ring.
struct ProgressRing: View {
    var fraction: Double
    var size: CGFloat = 20
    var body: some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.2), lineWidth: size * 0.12)
            Circle().trim(from: 0, to: fraction).stroke(Color.primary, style: StrokeStyle(lineWidth: size * 0.12, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: size, height: size)
    }
}

/// Find an app by name, or bring one in.
struct ProjectSearchSheet: View {
    var projects: [Project]
    var open: (Project) -> Void
    var bringIn: () -> Void
    @State private var query = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(projects.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }) { p in
                    Button { open(p) } label: {
                        HStack(spacing: 12) {
                            AppThumb(project: p, size: 34)
                            Text(p.name).tkFont(16)
                            Spacer()
                            Text(shortAgo(p.updatedAt)).tkFont(13).foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                }
                Section { Button { bringIn() } label: { Label("Bring in a project", systemImage: "tray.and.arrow.down") } }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Your apps")
            .navigationTitle("Find an app")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

/// The Home fuel gauge: a flat arc with the percent left inside.
struct FuelHeader: View {
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance

    var body: some View {
        let fuel = model.prepaidFuel
        let tint: Color = (fuel.fraction ?? 1) <= 0.1 ? .orange : appearance.accentColor
        HStack(spacing: 12) {
            if let f = fuel.fraction {
                FuelArc(fraction: f, size: 56, lineWidth: 5, tint: tint, showsPercent: true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Fuel").tkFont(13, weight: .semibold)
                Text(fuel.label.map { "\($0) on OneProvider" } ?? "Your OneProvider balance shows here once Rocket can read it.")
                    .tkFont(12).foregroundStyle(.secondary).monospacedDigit()
            }
        }
        .padding(.leading, 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Fuel: " + (fuel.label ?? "balance not read yet"))
    }
}

struct ModePill: View {
    @Binding var mode: BuildMode
    @Environment(Appearance.self) private var appearance

    var body: some View {
        HStack(spacing: 2) {
            ForEach(BuildMode.allCases, id: \.self) { m in
                Button {
                    withAnimation(.snappy) { mode = m }
                } label: {
                    Text(m.title)
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14)
                        .frame(minHeight: 36)
                        .foregroundStyle(mode == m ? appearance.onAccent : .primary)
                        .background(Capsule().fill(mode == m ? AnyShapeStyle(appearance.accentGradient) : AnyShapeStyle(Color.clear)))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Color(uiColor: .tertiarySystemFill), in: Capsule())
        .sensoryFeedback(.selection, trigger: mode)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Build mode")
    }
}

struct ProjectBadge: View {
    var name: String
    var size: CGFloat = 42
    @Environment(Appearance.self) private var appearance

    /// A plain initial: primary text on a neutral fill with a hairline, no colours.
    var body: some View {
        Text(String(name.prefix(1)).uppercased())
            .font(.system(size: size * 0.42, weight: .semibold, design: .rounded))
            .foregroundStyle(.primary)
            .frame(width: size, height: size)
            .background(Circle().fill(Color.primary.opacity(0.07)))
            .overlay(Circle().strokeBorder(Color.primary.opacity(0.1)))
    }
}

/// Step 8: bring in a project from a ZIP or a GitHub address. The build computer unpacks it with
/// strict checks; its own rules, hooks and workflows are switched off until the owner looks at them.
struct ImportSheet: View {
    var done: (Project) -> Void
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.dismiss) private var dismiss
    enum Source: String, CaseIterable { case zip = "ZIP file", github = "GitHub" }
    @State private var source: Source = LaunchOptions.screen == "home-import-github" ? .github : .zip
    @State private var name = ""
    @State private var url = ""
    @State private var zip: (name: String, data: Data)?
    @State private var picking = false
    @State private var working = false

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Bring in a project").tkFont(24, weight: .semibold)
                    Spacer()
                    GlassCircle(systemName: "xmark", label: "Close") { dismiss() }
                }
                .padding(.bottom, 4)
                Text("From a ZIP file or one of your GitHub repos.").tkFont(15).foregroundStyle(t.secondary)
                Picker("From", selection: $source) { ForEach(Source.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                    .pickerStyle(.segmented)
                    .padding(.top, 6)
                if source == .github {
                    GitHubRepoPicker(url: $url, name: $name)
                } else {
                VStack(alignment: .leading, spacing: 0) {
                    TextField("Name (optional)", text: $name)
                        .tkFont(16).padding(.horizontal, 16).frame(minHeight: 54)
                    Rectangle().fill(t.hairline).frame(height: 1).padding(.leading, 16)
                    if source == .zip {
                        Button { picking = true } label: {
                            HStack {
                                Image(systemName: zip == nil ? "folder" : "doc.zipper").foregroundStyle(appearance.accentColor)
                                Text(zip?.name ?? "Choose a ZIP").foregroundStyle(t.text)
                                Spacer()
                                Image(systemName: "chevron.right").tkFont(12, weight: .semibold).foregroundStyle(t.tertiary)
                            }
                            .tkFont(16).padding(.horizontal, 16).frame(minHeight: 54).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(t.surface))
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(t.hairline))
                }
                Button {
                    working = true
                    Task {
                        let p = await model.importProject(name: finalName, zip: source == .zip ? zip?.data : nil,
                                                          githubURL: source == .github ? githubURL : nil)
                        working = false
                        if let p { done(p) }
                    }
                } label: {
                    Group { if working { ProgressView().tint(appearance.onAccent) } else { Text("Bring it in") } }
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(AccentPillStyle(height: 52))
                .disabled(!ready || working)
                .padding(.top, 8)
            }
            .padding(20)
        }
        .scrollIndicators(.hidden)
        .presentationCornerRadius(40)
        .presentationBackground(t.sheet)
        .sheet(isPresented: $picking) {
            // Every file shows; a folder comes in zipped, anything that isn't a ZIP is explained.
            DocumentPicker(multiple: false) { picked in
                guard let f = picked.first else { return }
                guard (f.name as NSString).pathExtension.lowercased() == "zip" else {
                    model.problem = FriendlyError("Pick a ZIP of the app, or its folder.", action: "OK"); return
                }
                if f.data.count > 100 * 1024 * 1024 { model.problem = FriendlyError("That ZIP is over 100 MB.", action: "OK"); return }
                zip = (f.name, f.data)
                if name.isEmpty { name = ((f.name as NSString).deletingPathExtension).replacingOccurrences(of: "-", with: " ").capitalized }
            }
            .ignoresSafeArea()
        }
    }

    /// Accepts "owner/repo", "github.com/owner/repo" or a full https address.
    private var githubURL: String {
        var u = url.trimmingCharacters(in: .whitespaces)
        if u.hasPrefix("http://") { u = "https://" + u.dropFirst(7) }
        if !u.hasPrefix("https://") { u = u.hasPrefix("github.com/") ? "https://" + u : "https://github.com/" + u }
        return u
    }

    private var finalName: String {
        let n = name.trimmingCharacters(in: .whitespaces)
        if !n.isEmpty { return n }
        return url.split(separator: "/").last.map { String($0).replacingOccurrences(of: ".git", with: "") } ?? "Imported app"
    }

    private var ready: Bool {
        switch source {
        case .zip: return zip != nil
        case .github:
            let u = githubURL.lowercased()
            return u.hasPrefix("https://github.com/") && u.split(separator: "/").count >= 4
        }
    }
}

/// The signing certificate ends soon (read from Rocket's own profile): an inline note 30, 7 and 1 day ahead.
/// Dismissing hides it until the next step.
struct CertificateBanner: View {
    @State private var days: Int? = LaunchOptions.screen == "home-cert-expiring" ? 6 : SigningProfile.load()?.daysLeft()
    @AppStorage("certWarnDismissedStep") private var dismissedStep = 0

    var body: some View {
        if let days, let text = CertificateWarning.message(daysLeft: days), dismissedStep != CertificateWarning.step(daysLeft: days) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "checkmark.seal.fill").foregroundStyle(.orange)
                Text(text).tkFont(13).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Button { dismissedStep = CertificateWarning.step(daysLeft: days) } label: {
                    Image(systemName: "xmark").font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                }
                .frame(minWidth: 32, minHeight: 32).accessibilityLabel("Hide")
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .accessibilityIdentifier("certificateBanner")
        }
    }
}
