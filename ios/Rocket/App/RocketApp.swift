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
        if !LaunchOptions.demo { CrashReports.shared.start() }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(appearance)
                .environment(model)
                .modelContainer(container)
                .tint(Color.ink)
                .onAppear { WindowTint.apply(appearance) }
                .preferredColorScheme(forcedScheme ?? appearance.scheme)
                .onOpenURL { LaunchShow.shared.skip(); model.handle(url: $0) }
                .closesKeyboardEverywhere()
                .onChange(of: scenePhase, initial: true) { _, phase in
                    if phase == .active { LaunchShow.shared.begin() }
                    if phase == .background { LaunchShow.shared.leave() }
                }
                .onChange(of: scenePhase) { _, phase in
                    // Leaving with a build running: ask iOS for a check-in later (it decides when).
                    if phase == .background, !model.buildComputer.runningJob.isEmpty { BackgroundWork.schedule() }
                    // The chats are on disk before iOS may end the app.
                    if phase == .background { ChatStore.shared.flush() }
                    // Back from approving in Safari: ask GitHub for the token right away.
                    if phase == .active { model.checkSignInNow() }
                    // The GitHub sign-in lasts 8 hours: renew it before anything here needs it.
                    if phase == .active, !model.demo { Task { await model.keepSignInFresh() } }
                    // Providers and connectors added or changed on Fly.io (or models added on a provider's site) show up.
                    if phase == .active, !model.demo, model.buildComputer.isReady { Task { await model.loadFly(quietly: true) } }
                    // Back from the background: pick up any run that ended while the connection was asleep.
                    // A fresh live connection too: the old one may have died silently while the phone was locked.
                    if phase == .active, !model.demo, !model.buildComputer.runningJob.isEmpty { Task { await model.buildComputer.refreshLive(model) } }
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
    private let launch = LaunchShow.shared

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.ground.ignoresSafeArea()
            Group {
                switch model.phase {
                case .loading: ProgressView().controlSize(.large).frame(maxHeight: .infinity).launchBody()
                case .signIn: SignInView().launchBody()
                case .signedInProblem: SignedInProblemView().launchBody()
                case .keys: KeysOnboardingView().launchBody()
                case .limits: SourceLimitsView().launchBody()
                case .ready: Shell()
                }
            }
            .animation(.smooth, value: model.phase)

            if let undo = model.pendingUndo {
                UndoToast(text: undo.text, undo: undo.undo).padding(.bottom, 150)
            }
        }
        .overlay { if launch.showing { LaunchOverlay() } }
        .statusBarHidden(launch.showing && !launch.melting)
        // Anything with something to say waits for the launch to finish.
        .alert(model.problem?.message ?? "", isPresented: Binding(get: { model.problem != nil && !launch.showing }, set: { if !$0 { model.problem = nil } })) {
            if model.problem?.action == FriendlyError.signInAgainAction {
                Button("Sign in again") { model.signInAgain() }
                Button("Not now", role: .cancel) { model.problem = nil }
            } else {
                Button(model.problem?.action ?? "OK") { model.problem = nil }
            }
        } message: {
            if let d = model.problem?.detail, !d.isEmpty, !(model.problem?.message ?? "").contains(d) {
                Text(SecretScrubber.scrub(String(d.prefix(300))))
            }
        }
        .sheet(item: Binding(get: { launch.showing ? nil : model.phoneRequest }, set: { if $0 == nil, let r = model.phoneRequest { model.answerPhone(r, ok: false, result: nil, error: "The owner closed the request on the phone.", files: nil) } })) { r in
            PhoneRequestSheet(request: r) { ok, result, error, files in model.answerPhone(r, ok: ok, result: result, error: error, files: files) }
                .presentationDetents([.medium])
        }
        .sheet(item: Binding(get: { model.phase == .ready && !launch.showing ? model.incomingFile : nil }, set: { if $0 == nil { model.incomingFile = nil } })) { f in
            CopyToRocketSheet(file: f)
        }
        .sheet(item: Binding(get: { launch.showing ? nil : model.repoBlocked.map { RepoHelpItem(error: $0) } }, set: { if $0 == nil { model.repoBlocked = nil } })) { item in
            RepoHelpSheet(error: item.error)
        }
        .task {
            model.attach(context)
            await model.start()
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
