import SwiftUI
import SwiftData
import RocketCore

@main
struct RocketApp: App {
    @State private var appearance: Appearance
    @State private var model: AppModel
    private let container: ModelContainer
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let appearance = Appearance()
        _appearance = State(initialValue: appearance)
        _model = State(initialValue: AppModel(demo: LaunchOptions.demo, appearance: appearance))
        let config = ModelConfiguration(isStoredInMemoryOnly: LaunchOptions.demo)
        container = (try? ModelContainer(for: CacheEntry.self, configurations: config))
            ?? (try! ModelContainer(for: CacheEntry.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true)))
        BackgroundWork.register()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(appearance)
                .environment(model)
                .modelContainer(container)
                .tint(Color.primary)
                .onAppear { WindowTint.apply(appearance) }
                .preferredColorScheme(forcedScheme ?? appearance.palette.scheme)
                .onOpenURL { model.handle(url: $0) }
                .closesKeyboardEverywhere()
                .onChange(of: scenePhase) { _, phase in
                    // Leaving with a build running: ask iOS for a check-in later (it decides when).
                    if phase == .background, !model.buildComputer.runningJob.isEmpty { BackgroundWork.schedule() }
                    // Back from approving in Safari: ask GitHub for the token right away.
                    if phase == .active { model.checkSignInNow() }
                    // Back from the background: pick up any run that ended while the connection was asleep.
                    if phase == .active, !model.demo, !model.buildComputer.runningJob.isEmpty { Task { await model.buildComputer.catchUp(model) } }
                }
        }
    }

    private var forcedScheme: ColorScheme? {
        switch LaunchOptions.appearance {
        case "dark": return .dark
        case "light": return .light
        default: return nil
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.modelContext) private var context

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch model.phase {
                case .loading: ProgressView().controlSize(.large)
                case .signIn: SignInView()
                case .signedInProblem: SignedInProblemView()
                case .keys: KeysOnboardingView()
                case .limits: SourceLimitsView()
                case .ready: MainTabs()
                }
            }
            .animation(.smooth, value: model.phase)

            if let undo = model.pendingUndo {
                UndoToast(text: undo.text, undo: undo.undo).padding(.bottom, 90)
            }
        }
        .alert(model.problem?.message ?? "", isPresented: Binding(get: { model.problem != nil }, set: { if !$0 { model.problem = nil } })) {
            Button(model.problem?.action ?? "OK") { model.problem = nil }
        } message: {
            if let d = model.problem?.detail, !d.isEmpty, !(model.problem?.message ?? "").contains(d) {
                Text(SecretScrubber.scrub(String(d.prefix(300))))
            }
        }
        .sheet(item: Binding(get: { model.phoneRequest }, set: { if $0 == nil, let r = model.phoneRequest { model.answerPhone(r, ok: false, result: nil, error: "The owner closed the request on the phone.", files: nil) } })) { r in
            PhoneRequestSheet(request: r) { ok, result, error, files in model.answerPhone(r, ok: ok, result: result, error: error, files: files) }
                .presentationDetents([.medium])
        }
        .sheet(item: Binding(get: { model.phase == .ready ? model.incomingFile : nil }, set: { if $0 == nil { model.incomingFile = nil } })) { f in
            CopyToRocketSheet(file: f)
        }
        .sheet(item: Binding(get: { model.repoBlocked.map { RepoHelpItem(error: $0) } }, set: { if $0 == nil { model.repoBlocked = nil } })) { item in
            RepoHelpSheet(error: item.error)
        }
        .task {
            model.attach(context)
            await model.start()
        }
    }
}

/// Places you can go from Home besides a project.
enum MainRoute: Hashable { case integrations }

/// Home is the root; projects and Connections are pushed on top of it.
struct MainTabs: View {
    @Environment(AppModel.self) private var model
    @State private var newChat = LaunchOptions.screen == "new-chat"
    @State private var path: NavigationPath = {
        var p = NavigationPath()
        if (LaunchOptions.screen ?? "").hasPrefix("integrations") { p.append(MainRoute.integrations) }
        return p
    }()

    var body: some View {
        NavigationStack(path: $path) {
            HomeView(path: $path)
                .tkPage()
                .navigationDestination(for: Project.self) { WorkspaceView(project: $0) }
                .navigationDestination(for: MainRoute.self) { r in
                    switch r {
                    case .integrations: IntegrationsView().tkPage()
                    }
                }
        }
        .fullScreenCover(isPresented: $newChat) {
            NewChatView { p in
                newChat = false
                path.append(p)
            }
        }
    }
}

/// UIKit-presented screens (Files picker, share sheet, alerts, menus) follow the window's tint, not
/// SwiftUI's, so the window gets the primary label colour too; otherwise they fall back to system blue.
@MainActor
enum WindowTint {
    static func apply(_ appearance: Appearance) {
        let c = UIColor.label
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for w in scene.windows { w.tintColor = c }
        }
    }
}

/// How much space at the bottom of a tab's scroll content keeps the last row above the floating bar.
private struct FloatingBarClearanceKey: EnvironmentKey { static let defaultValue: CGFloat = 0 }
extension EnvironmentValues {
    var floatingBarClearance: CGFloat {
        get { self[FloatingBarClearanceKey.self] }
        set { self[FloatingBarClearanceKey.self] = newValue }
    }
}

/// Put at the end of a tab's scroll content.
struct FloatingBarClearance: View {
    @Environment(\.floatingBarClearance) private var clearance
    var body: some View { Color.clear.frame(height: clearance).accessibilityHidden(true) }
}
