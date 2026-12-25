import SwiftUI
import RocketCore

/// Every checkpoint in this project, from the build computer's history. "Go back to this point"
/// restores the files as they were then, as a new checkpoint, so later work isn't lost.
struct HistorySheet: View {
    let slug: String
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme
    @State private var items: [Checkpoint] = []
    @State private var loading = true
    @State private var problem: String?
    @State private var restoring: String?
    @State private var confirm: Checkpoint?

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        NavigationStack {
            Group {
                if loading { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
                else if let problem { Text(problem).tkFont(15).foregroundStyle(.orange).padding(24) }
                else if items.isEmpty {
                    Text("No checkpoints yet. Saves from Chat, Quick Build and the file editor show up here.")
                        .tkFont(15).foregroundStyle(.secondary).padding(24)
                } else {
                    List {
                        ForEach(items) { c in
                            Button { confirm = c } label: {
                                HStack(alignment: .top, spacing: 12) {
                                    Image(systemName: "clock.arrow.circlepath").foregroundStyle(appearance.accentColor)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(c.subject).tkFont(15, weight: .medium).foregroundStyle(t.text)
                                            .multilineTextAlignment(.leading)
                                        Text("\(Self.when(c.at)) · \(c.sha.prefix(7))")
                                            .tkFont(12).foregroundStyle(t.secondary).monospacedDigit()
                                    }
                                    Spacer()
                                    if restoring == c.sha { ProgressView().controlSize(.small) }
                                }
                                .padding(.vertical, 4)
                            }
                            .disabled(restoring != nil)
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("History")
            .navigationBarTitleDisplayMode(.large)
            .tkOpaqueSheet()
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .task { await load() }
            .confirmationDialog("Go back to this point?", isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } }), titleVisibility: .visible) {
                Button("Go back") {
                    if let c = confirm { Task { await restore(c) } }
                    confirm = nil
                }
                Button("Cancel", role: .cancel) { confirm = nil }
            } message: {
                Text("The app's files go back to how they were after this save. It's saved as a new checkpoint, so later work isn't lost and you can go forward again.")
            }
        }
    }

    private func load() async {
        loading = true
        problem = nil
        defer { loading = false }
        do { items = try await model.history(slug) }
        catch let e as FriendlyError { problem = e.message }
        catch { problem = "Rocket couldn't load the history." }
    }

    private func restore(_ c: Checkpoint) async {
        restoring = c.sha
        defer { restoring = nil }
        do {
            try await model.restoreCheckpoint(slug, sha: c.sha)
            dismiss()
        } catch let e as FriendlyError { problem = e.message }
        catch { problem = "Rocket couldn't go back to that point." }
    }

    private static let fmt: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        return f
    }()
    static func when(_ d: Date) -> String { fmt.string(from: d) }
}

/// Problems recorded in rocket-data, so they can be read and explained without opening logs.
struct ProblemsSheet: View {
    var slug: String?
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @Environment(Appearance.self) private var appearance
    @State private var items: [Problem] = []
    @State private var loading = true
    @State private var problem: String?

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        NavigationStack {
            Group {
                if loading { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
                else if let problem { Text(problem).tkFont(15).foregroundStyle(.orange).padding(24) }
                else if items.isEmpty {
                    Text("No problems recorded yet. When a build or a check fails, it shows up here in plain words.")
                        .tkFont(15).foregroundStyle(.secondary).padding(24)
                } else {
                    List {
                        ForEach(items) { p in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(p.message).tkFont(15).foregroundStyle(t.text)
                                HStack(spacing: 8) {
                                    if let k = p.kind, !k.isEmpty { Text(k).tkFont(12).foregroundStyle(t.secondary) }
                                    if let s = p.slug, !s.isEmpty { Text(model.project(s)?.name ?? s).tkFont(12).foregroundStyle(t.secondary) }
                                    Text(HistorySheet.when(p.at)).tkFont(12).foregroundStyle(t.tertiary)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Problems")
            .navigationBarTitleDisplayMode(.large)
            .tkOpaqueSheet()
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .task {
                loading = true
                defer { loading = false }
                do { items = try await model.problems(slug: slug) }
                catch let e as FriendlyError { problem = e.message }
                catch { problem = "Rocket couldn't load the problems list." }
            }
        }
    }
}
