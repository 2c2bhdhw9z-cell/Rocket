import SwiftUI
import RocketCore

/// New chat: describe an app; the project is made at once and the request goes to the build computer.
struct NewChatView: View {
    var opened: (Project) -> Void
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss
    @State private var prompt = ""
    @State private var attachments: [Attachment] = []
    @State private var creating = false
    @State private var importing = false
    @State private var glyph = 0
    @FocusState private var focused: Bool

    private let ideas: [(String, String)] = [
        ("iphone", "Real iPhone-sized web apps you can try as you build"),
        ("gamecontroller", "Games with a live preview"),
        ("map", "A roadmap of milestones, built one at a time"),
        ("cylinder.split.1x2", "Logins and saved data with Supabase"),
        ("chevron.left.forwardslash.chevron.right", "Every file is yours, on your GitHub"),
    ]

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        VStack(spacing: 0) {
            ZStack {
                Text("New chat").tkFont(17, weight: .semibold)
                HStack {
                    GlassCircle(systemName: "xmark", accentGlyph: true, label: "Close") { dismiss() }
                    Spacer()
                    GlassCircle(systemName: "tray.and.arrow.down", accentGlyph: true, label: "Bring in a project") { importing = true }
                }
            }
            .padding(.horizontal, 18).padding(.top, 8)
            Spacer()
            VStack(spacing: 16) {
                Image(systemName: ideas[glyph].0)
                    .font(.system(size: 64, weight: .light))
                    .foregroundStyle(t.text.opacity(0.22))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(height: 90)
                Text(ideas[glyph].1).tkFont(13, weight: .semibold).foregroundStyle(t.tertiary)
                    .multilineTextAlignment(.center).padding(.horizontal, 40)
                    .id(glyph).transition(.opacity)
            }
            Spacer()
            Composer(draft: $prompt, attachments: $attachments, placeholder: "What do you want to make?", canSend: !creating) { Task { await make() } }
                .focused($focused)
                .padding(.horizontal, 14).padding(.bottom, 10)
                .overlay { if creating { ProgressView().controlSize(.large) } }
        }
        .tkPage()
        .sheet(isPresented: $importing) { ImportSheet { p in importing = false; opened(p) } }
        .onAppear { focused = !model.demo }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2.6))
                withAnimation(.smooth) { glyph = (glyph + 1) % ideas.count }
            }
        }
    }

    private func make() async {
        let text = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        creating = true
        defer { creating = false }
        // The project is made right away; the request goes to the build computer, which sets itself up if needed.
        let photos = attachments.photos, files = attachments.files
        if let p = await model.createProject(name: HomeView.name(from: text), mode: .quick, firstMessage: model.demo ? text : nil) {
            prompt = ""
            attachments = []
            opened(p)
            if !model.demo { Task { await model.sendChat(text, slug: p.slug, milestoneId: nil, images: photos, files: files) } }
        }
    }
}
