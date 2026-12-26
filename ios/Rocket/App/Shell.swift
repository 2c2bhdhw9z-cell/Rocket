import SwiftUI
import RocketCore

/// The app once you're signed in. One screen: the app you're working on (its chat, plan, files or preview), or a
/// new one. Your apps wait behind the menu button and slide in from the left.
struct Shell: View {
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.accessibilityReduceMotion) private var calm
    @Environment(\.colorScheme) private var scheme
    /// The app that was open last ("" = a new app), so Rocket opens where you left it.
    @AppStorage("lastApp") private var lastApp = "?"
    @State private var slug: String?
    @State private var tab: WorkspaceTab = .chat
    @State private var drawer = LaunchOptions.screen?.hasPrefix("apps") == true
    /// How far the drawer is open while a finger moves it (0...1).
    @State private var pull: CGFloat?
    @State private var aboutApp = ["workspace-context", "workspace-context-detail"].contains(LaunchOptions.screen ?? "")
    @State private var ready = false
    @State private var bringingIn = ["home-import", "home-import-github"].contains(LaunchOptions.screen ?? "")

    private var project: Project? { slug.flatMap { s in model.projects.visible.first { $0.slug == s } } }

    var body: some View {
        @Bindable var model = model
        GeometryReader { g in
            let wide = min(360, g.size.width * 0.82)
            let open = pull ?? (drawer ? 1 : 0)
            ZStack(alignment: .topLeading) {
                Color.ground.ignoresSafeArea()
                AppDrawer(current: project?.slug, open: { go(to: $0) }, newApp: { go(to: nil) }, bringIn: { bringingIn = true })
                    .frame(width: wide)
                    .opacity(open > 0 ? 1 : 0)
                    .accessibilityHidden(!drawer)
                main
                    .background(Color.ground.ignoresSafeArea())
                    .accessibilityHidden(drawer)
                    .overlay {
                        // Only there with the drawer: closed, it still covered every screen for VoiceOver.
                        if open > 0 || pull != nil {
                            Color.black.opacity(0.45 * open).ignoresSafeArea()
                                .contentShape(Rectangle())
                                .onTapGesture { show(false) }
                                .gesture(slide(wide))
                                .accessibilityLabel("Close your apps").accessibilityAddTraits(.isButton)
                                .transition(.opacity)
                        }
                    }
                    .overlay(alignment: .leading) {
                        // The left edge pulls the drawer in.
                        if open == 0 || pull != nil {
                            Color.clear.frame(width: 16).contentShape(Rectangle()).gesture(slide(wide)).padding(.top, 60).accessibilityHidden(true)
                        }
                    }
                    .mask { RoundedRectangle(cornerRadius: 44 * min(1, open * 3), style: .continuous).ignoresSafeArea() }
                    .offset(x: wide * open)
            }
        }
        .onAppear(perform: start)
        .sheet(isPresented: $model.settingsOpen) { SettingsSheet().preferredColorScheme(appearance.scheme) }
        .sheet(isPresented: $model.connectorsOpen) { ConnectorsSheet().preferredColorScheme(appearance.scheme) }
        .shortSheet(isPresented: $model.fuelOpen) { FuelSheet().preferredColorScheme(appearance.scheme) }
        .sheet(isPresented: $bringingIn) { ImportSheet { p in bringingIn = false; go(to: p.slug) } }
        .onChange(of: model.openRequest) { _, asked in
            // A notification, the Lock Screen or "Copy to Rocket" asked for an app.
            guard let asked, model.projects.projects.contains(where: { $0.slug == asked }) else { return }
            model.openRequest = nil
            model.settingsOpen = false
            go(to: asked)
        }
        .task {
            await model.loadKeyBalance()
            await model.dailySpendCheck()
            await model.refreshE2BCredit()
        }
    }

    // MARK: The screen itself

    private var main: some View {
        ZStack {
            if let project {
                ProjectScreen(project: project, tab: $tab, aboutApp: $aboutApp)
                    .id(project.slug)
                    .transition(.opacity)
            } else if ready {
                NewAppScreen(opened: { go(to: $0.slug) }, bringIn: { bringingIn = true })
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .safeAreaBar(edge: .top, spacing: 0) {
            TopBar(project: project, menu: { show(true) }, about: { aboutApp = true })
                .barFade(.top)
                // iOS turns a bar dark over a dark picture, also in a light app.
                .environment(\.colorScheme, scheme)
                .launchBar(from: .top)
        }
    }

    // MARK: Moving around

    private func start() {
        guard !ready else { return }
        ready = true
        let list = model.projects.visible
        if model.demo {
            let s = LaunchOptions.screen ?? ""
            slug = s == "canvas-empty" ? "grocery-list" : ["workspace", "canvas", "roadmap", "apps"].contains(where: s.hasPrefix) ? list.first?.slug : nil
        } else if lastApp == "?" {
            slug = list.max { $0.updatedAt < $1.updatedAt }?.slug
        } else {
            slug = list.contains { $0.slug == lastApp } ? lastApp : nil
        }
    }

    private func go(to next: String?) {
        let same = next == project?.slug
        withAnimation(calm ? nil : .smooth(duration: 0.3)) {
            slug = next
            if !same { tab = .chat }
        }
        if !model.demo { lastApp = next ?? "" }
        show(false)
    }

    private func show(_ on: Bool) {
        if on { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
        withAnimation(calm ? .easeOut(duration: 0.2) : .spring(response: 0.42, dampingFraction: 0.88)) { drawer = on; pull = nil }
    }

    private func slide(_ wide: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 10, coordinateSpace: .global)
            .onChanged { v in pull = min(1, max(0, (drawer ? 1 : 0) + v.translation.width / wide)) }
            .onEnded { v in show((drawer ? 1 : 0) + v.predictedEndTranslation.width / wide > 0.5) }
    }
}

// MARK: Top bar

/// Your apps, the app you're in (tap it for everything about it), fuel and you.
struct TopBar: View {
    var project: Project?
    var menu: () -> Void
    var about: () -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 8) {
            GlassCircle(ic: "menu", size: 48, label: "Your apps", action: menu)
            Spacer(minLength: 0)
            if let project { pill(project) }
            Spacer(minLength: 0)
            HStack(spacing: 0) {
                Button { model.fuelOpen = true } label: {
                    Image(ic: "fuel").icon(24).foregroundStyle(model.fuelLow ? Color.need : Color.ink)
                        .frame(width: 42, height: 48).contentShape(Rectangle())
                }
                .accessibilityLabel("Fuel" + (model.prepaidFuel.label.map { ", \($0)" } ?? ""))
                .accessibilityIdentifier("fuelButton")
                Button { model.settingsOpen = true } label: {
                    AvatarImage(user: model.user, size: 34).frame(width: 42, height: 48).contentShape(Rectangle())
                }
                .accessibilityLabel("Settings")
                .accessibilityIdentifier("settingsButton")
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 4)
            .rocketGlass(Capsule())
        }
        .padding(.horizontal, 14).padding(.top, 6).padding(.bottom, 8)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func pill(_ p: Project) -> some View {
        let state = model.state(of: p.slug)
        return Button(action: about) {
            HStack(spacing: 10) {
                AppThumb(project: p, size: 32)
                VStack(alignment: .leading, spacing: 0) {
                    Text(p.name).tkFont(15, weight: .semibold).foregroundStyle(Color.ink).lineLimit(1)
                    Text(model.signInEnded ? "Sign-in ended" : state.word).tkFont(12.5).lineLimit(1)
                        .foregroundStyle(model.signInEnded || state.pulse == .need ? Color.need : Color.soft)
                        .contentTransition(.opacity)
                }
            }
            .padding(.leading, 8).padding(.trailing, 18)
            .frame(height: 48)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .rocketGlass(Capsule())
        .frame(maxWidth: 200)
        .animation(.smooth, value: state.word)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Chats, publishing, history and more")
        .accessibilityIdentifier("appPill")
    }
}

// MARK: Your apps

/// Everything you've made, pinned ones first, with how each is doing.
struct AppDrawer: View {
    var current: String?
    var open: (String) -> Void
    var newApp: () -> Void
    var bringIn: () -> Void
    @Environment(AppModel.self) private var model
    @State private var query = ""
    @State private var renaming: Project?
    @State private var newName = ""
    @State private var deleting: Project?

    var body: some View {
        let all = model.projects.visible
        let list = query.isEmpty ? all : all.filter { $0.name.localizedCaseInsensitiveContains(query) }
        VStack(alignment: .leading, spacing: 0) {
            BigTitle("Your apps").padding(.top, 14).padding(.bottom, 12)
            if all.count > 7 || !query.isEmpty { RKSearch(prompt: "Find an app", text: $query).padding(.bottom, 10) }
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(list) { p in
                        Button { open(p.slug) } label: { row(p) }
                            .buttonStyle(Press())
                            .contextMenu { menu(p) }
                            .accessibilityLabel("Open \(p.name), \(model.state(of: p.slug).word)")
                    }
                    if list.isEmpty {
                        Text(all.isEmpty ? "Nothing here yet. Tap + and say what you want to make." : "No app is called that.")
                            .tkFont(16).foregroundStyle(Color.soft)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 6).padding(.top, 4)
                    }
                }
                .padding(.bottom, 12)
            }
            .scrollIndicators(.hidden)
            HStack {
                Button { model.settingsOpen = true } label: {
                    HStack(spacing: 10) { Image(ic: "tune").icon(24); Text("Settings").tkFont(17, weight: .medium) }
                        .foregroundStyle(Color.ink).padding(.leading, 16).padding(.trailing, 20).frame(height: 56).contentShape(Capsule())
                }
                .buttonStyle(.plain).rocketGlass(Capsule())
                Spacer()
                Menu {
                    Button { newApp() } label: { Label("New app", ic: "plus") }
                    Button { bringIn() } label: { Label("Bring in a project", ic: "folder") }
                } label: {
                    Image(ic: "plus").icon(26).foregroundStyle(Color.ink).frame(width: 56, height: 56).contentShape(Circle())
                } primaryAction: { newApp() }
                .buttonStyle(.plain).rocketGlass(Circle())
                .accessibilityLabel("New app")
            }
            .padding(.horizontal, 4).padding(.top, 8).padding(.bottom, 6)
        }
        .padding(.horizontal, 12)
        .alert("Rename app", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $newName)
            Button("Save") { if let r = renaming { model.rename(r, to: newName) }; renaming = nil }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
        .alert(deleting.map { "Delete “\($0.name)”?" } ?? "", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            Button("Delete app", role: .destructive) { if let p = deleting { model.delete(p) }; deleting = nil }
            Button("Cancel", role: .cancel) { deleting = nil }
        } message: {
            if let p = deleting { Text(DeleteWords.message(p, published: model.published[p.slug] != nil)) }
        }
    }

    private func row(_ p: Project) -> some View {
        let state = model.state(of: p.slug)
        return HStack(spacing: 12) {
            AppThumb(project: p, size: 40)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    Text(p.name).tkFont(16.5, weight: .semibold).foregroundStyle(Color.ink).lineLimit(1)
                    if p.pinned { Image(ic: "pin").icon(15).foregroundStyle(Color.faint) }
                }
                HStack(spacing: 6) {
                    if let pulse = state.pulse { PulseRing(pulse: pulse) }
                    Text(state.word).tkFont(14.5).foregroundStyle(state.pulse == .need ? Color.need : Color.soft)
                }
            }
            Spacer(minLength: 4)
            Text(shortTime(p.updatedAt)).tkFont(14).foregroundStyle(Color.faint).monospacedDigit()
        }
        .padding(10)
        .frame(minHeight: 64)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(p.slug == current ? Color.card : .clear))
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    @ViewBuilder private func menu(_ p: Project) -> some View {
        Button { open(p.slug) } label: { Label("Open", ic: "out") }
        Button { model.togglePin(p) } label: { Label(p.pinned ? "Unpin" : "Pin", ic: p.pinned ? "unpin" : "pin") }
        Button { newName = p.name; renaming = p } label: { Label("Rename", ic: "pencil") }
        Button(role: .destructive) { deleting = p; Task { await model.loadPublished(p.slug) } } label: { Label("Delete", ic: "trash") }
    }

    /// "now", "4m", "3d".
    private func shortTime(_ d: Date) -> String {
        let s = shortAgo(d)
        return s == "just now" ? "now" : s.replacingOccurrences(of: " ago", with: "")
    }
}
