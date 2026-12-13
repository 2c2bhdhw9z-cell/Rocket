import SwiftUI
import RocketCore

/// Full-screen skills.sh search: every result the directory returns (it answers up to 200 and has
/// no next page), one row each with its repo and install count. Tapping a row goes back and reads it.
struct SkillSearchView: View {
    var demo = false
    let onPick: (SkillsDirectory.Hit) async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var hits: [SkillsDirectory.Hit] = []
    @State private var searching = false
    @State private var searched = ""
    @State private var problem: String?

    init(demo: Bool = false, onPick: @escaping (SkillsDirectory.Hit) async -> Void) {
        self.demo = demo
        self.onPick = onPick
        if demo {
            _query = State(initialValue: "swift")
            _searched = State(initialValue: "swift")
            _hits = State(initialValue: Self.demoHits)
        }
    }

    var body: some View {
        WithTK { t in
            ScrollView {
                LazyVStack(spacing: 10) {
                    if let problem {
                        Label(problem, systemImage: "exclamationmark.triangle.fill").tkFont(14).foregroundStyle(.orange)
                            .frame(maxWidth: .infinity, alignment: .leading).card(padding: 14, radius: 18)
                    } else if searching && hits.isEmpty {
                        ProgressView().padding(.top, 40)
                    } else if hits.isEmpty {
                        Text(searched.isEmpty ? "Type at least two letters to search the skills.sh directory." : "No skills match “\(searched)”.")
                            .tkFont(15).foregroundStyle(t.secondary).multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity).padding(.top, 40).padding(.horizontal, 24)
                    } else {
                        Text(hits.count == 1 ? "1 skill" : "\(hits.count) skills")
                            .tkFont(13, weight: .medium).foregroundStyle(t.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4)
                        ForEach(hits) { h in row(h, t) }
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
            }
            .scrollDismissesKeyboard(.immediately)
            .tkPage()
        }
        .navigationTitle("Search skills.sh")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Skill name or topic")
        .textInputAutocapitalization(.never).autocorrectionDisabled()
        .task(id: query) {
            guard !demo else { return }
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            await search(query)
        }
    }

    private func row(_ h: SkillsDirectory.Hit, _ t: TK) -> some View {
        Button {
            dismiss()
            Task { await onPick(h) }
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(h.name).tkFont(16, weight: .semibold).foregroundStyle(t.text).lineLimit(1)
                    Text(h.source).tkFont(13).foregroundStyle(t.secondary).lineLimit(1)
                }
                Spacer(minLength: 8)
                Text(SkillsDirectory.installsLabel(h.installs)).tkFont(13).foregroundStyle(t.secondary).lineLimit(1).fixedSize()
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(t.tertiary)
            }
            .contentShape(Rectangle())
            .card(padding: 14, radius: 18)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Reads this skill before anything is added")
    }

    private func search(_ q: String) async {
        let trimmed = q.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else { hits = []; searched = ""; problem = nil; return }
        searching = true; problem = nil
        defer { searching = false }
        do {
            let found = try await SkillsDirectory().search(trimmed)
            guard !Task.isCancelled else { return }
            hits = found; searched = trimmed
        } catch let f as FriendlyError { if !Task.isCancelled { problem = f.message } }
        catch { if !Task.isCancelled { problem = "skills.sh didn't answer just now." } }
    }

    /// The first live skills.sh rows for "swift", for the screenshot run only.
    static let demoHits: [SkillsDirectory.Hit] = [
        .init(id: "emilkowalski/skills/write-swift", source: "emilkowalski/skills", skillId: "write-swift", name: "write-swift", installs: 194349),
        .init(id: "clerk/skills/clerk-swift", source: "clerk/skills", skillId: "clerk-swift", name: "clerk-swift", installs: 15576),
        .init(id: "expo/skills/expo-ui-swiftui", source: "expo/skills", skillId: "expo-ui-swiftui", name: "Expo UI SwiftUI", installs: 12853),
        .init(id: "twostraws/swiftui-agent-skill/swiftui-pro", source: "twostraws/swiftui-agent-skill", skillId: "swiftui-pro", name: "swiftui-pro", installs: 39969),
        .init(id: "avdlee/swiftui-agent-skill/swiftui-expert-skill", source: "avdlee/swiftui-agent-skill", skillId: "swiftui-expert-skill", name: "swiftui-expert-skill", installs: 37575),
        .init(id: "github/awesome-copilot/swift-mcp-server-generator", source: "github/awesome-copilot", skillId: "swift-mcp-server-generator", name: "swift-mcp-server-generator", installs: 8772),
        .init(id: "aws/agent-toolkit-for-aws/aws-sdk-swift-usage", source: "aws/agent-toolkit-for-aws", skillId: "aws-sdk-swift-usage", name: "aws-sdk-swift-usage", installs: 7796),
        .init(id: "rivet-dev/skills/rivetkit-client-swiftui", source: "rivet-dev/skills", skillId: "rivetkit-client-swiftui", name: "rivetkit-client-swiftui", installs: 7325),
        .init(id: "rivet-dev/skills/rivetkit-client-swift", source: "rivet-dev/skills", skillId: "rivetkit-client-swift", name: "rivetkit-client-swift", installs: 7291),
        .init(id: "avdlee/swift-concurrency-agent-skill/swift-concurrency", source: "avdlee/swift-concurrency-agent-skill", skillId: "swift-concurrency", name: "swift-concurrency", installs: 18184),
    ]
}
