import SwiftUI
import RocketCore

enum WorkspaceTab: String, CaseIterable, Identifiable {
    case chat = "Chat", plan = "Plan", canvas = "Canvas", preview = "Preview"
    var id: String { rawValue }
    var icon: String { rawValue.lowercased() }
}

/// The app you're working on: its chat, plan, Canvas or the app itself, with the bar that switches between them.
struct ProjectScreen: View {
    let project: Project
    @Binding var tab: WorkspaceTab
    @Binding var aboutApp: Bool
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme
    @State private var openMilestoneId: String?
    @State private var keyboard = false
    @State private var shown = false
    @State private var stage = CanvasStage()
    /// Watched-page notes are written once per launch, the first time an app opens.
    private static var wroteNotes = false

    private var current: Project { model.project(project.slug) ?? project }

    var body: some View {
        ZStack {
            switch tab {
            case .chat: ChatTab(project: current, openMilestoneId: $openMilestoneId, show: { go($0) }).transition(Self.swap)
            case .plan: PlanTab(project: current, openMilestoneId: $openMilestoneId, show: { go($0) }).transition(Self.swap)
            case .canvas: CanvasTab(project: current, show: { go($0) }).transition(Self.swap)
            case .preview: PreviewTab(project: current, onSent: { go(.chat) }).transition(Self.swap)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .safeAreaBar(edge: .bottom, spacing: 0) {
            if !keyboard {
                TabBar(tab: tab, go: { go($0) })
                    .padding(.horizontal, 14).padding(.top, 10).padding(.bottom, 4)
                    .barFade(.bottom)
                    .environment(\.colorScheme, scheme)  // as in the top bar (Shell)
                    .launchBar(from: .bottom)
                    .transition(.opacity)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in withAnimation(.smooth(duration: 0.2)) { keyboard = true } }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in withAnimation(.smooth(duration: 0.25)) { keyboard = false } }
        .sheet(isPresented: $aboutApp) {
            AppSheet(project: current, goToChat: { go(.chat) }, planned: { go(.plan) }).preferredColorScheme(appearance.scheme)
        }
        .environment(stage)
        // One thing from the Canvas, big, over everything: it's clear, so the thing can grow out of its place.
        .fullScreenCover(item: Binding(get: { stage.open }, set: { if $0 == nil { stage.close() } })) { item in
            CanvasThing(project: current, opened: item, sent: { go(.chat) })
                .environment(stage)
                .presentationBackground(.clear)
        }
        .onAppear(perform: arrive)
        .onChange(of: model.openTabRequest) { _, _ in takeTabRequest() }
        .task {
            await model.loadRoadmap(project.slug)
            await model.loadCanvas(project.slug)
            await model.loadPublished(project.slug)
            await model.runDailyHelpers(project.slug)
            if !Self.wroteNotes, model.bcReady { Self.wroteNotes = true; await model.writeIntelligenceNotes() }
            if model.demo, LaunchOptions.screen == "workspace-milestone" {
                openMilestoneId = model.roadmap(for: project.slug).milestones.first { $0.status == .inProgress }?.id
            }
        }
    }

    private static let swap = AnyTransition.opacity.combined(with: .scale(scale: 0.985))

    private func go(_ next: WorkspaceTab) { withAnimation(.smooth(duration: 0.28)) { tab = next } }

    /// A notification asked for this app on a tab (Open preview, Go back to last working).
    private func takeTabRequest() {
        guard let t = model.openTabRequest else { return }
        model.openTabRequest = nil
        go(t)
    }

    private func arrive() {
        takeTabRequest()
        guard model.demo, !shown else { return }
        shown = true
        switch LaunchOptions.screen ?? "" {
        case "workspace-preview", "workspace-point": tab = .preview
        case "workspace-quick-list": tab = .plan
        case let s where s.hasPrefix("roadmap"): tab = .plan
        case let s where s.hasPrefix("workspace-canvas") || s.hasPrefix("canvas-"): tab = s == "canvas-chat" ? .chat : .canvas
        case "workspace-about", "workspace-project-skills", "workspace-rules", "workspace-helpers", "workspace-watch", "workspace-skill-draft",
             "workspace-history", "workspace-problems", "workspace-files", "workspace-file-edit", "workspace-app-sheet": aboutApp = true
        default: break
        }
    }
}

/// Chat, Plan and Canvas in one glass bar, and the round button that shows the app itself.
struct TabBar: View {
    var tab: WorkspaceTab
    var go: (WorkspaceTab) -> Void
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 0) {
                ForEach([WorkspaceTab.chat, .plan, .canvas]) { t in
                    let on = tab == t
                    Button { go(t) } label: {
                        Image(ic: t.icon).icon(26).foregroundStyle(on ? Color.ink : Color.soft)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background { if on { Capsule().fill(Color.ink.opacity(0.12)).matchedGeometryEffect(id: "on", in: ns) } }
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(t.rawValue)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(5)
            .frame(height: 60)
            .rocketGlass(Capsule(), interactive: false)
            .animation(.spring(response: 0.38, dampingFraction: 0.76), value: tab)
            let on = tab == .preview
            Button { go(on ? .chat : .preview) } label: {
                Image(ic: "preview").icon(26).foregroundStyle(on ? Color.onInk : Color.soft)
                    .frame(width: 60, height: 60)
                    .background { if on { Circle().fill(Color.ink) } }
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .rocketGlass(Circle())
            .accessibilityLabel("Preview your app")
            .accessibilityAddTraits(on ? .isSelected : [])
        }
        .sensoryFeedback(.selection, trigger: tab)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}
