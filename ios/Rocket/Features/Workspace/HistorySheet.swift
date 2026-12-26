import SwiftUI
import RocketCore

/// Every checkpoint in this project, from the build computer's history. "Go back to this point"
/// restores the files as they were then, as a new checkpoint, so later work isn't lost.
struct HistorySheet: View {
    let slug: String
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var items: [Checkpoint] = []
    @State private var loading = true
    @State private var problem: String?
    @State private var restoring: String?
    @State private var confirm: Checkpoint?

    var body: some View {
        RKForm {
            if loading || problem != nil || items.isEmpty {
                PageNote(text: loading ? nil : problem ?? "Nothing saved yet. Every change Rocket makes to this app shows up here.", problem: problem != nil)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { i, c in
                        if i > 0 { RKDivider() }
                        Button { confirm = c } label: {
                            HStack(spacing: 8) {
                                RKRow(icon: "history", title: c.subject, subtitle: Self.when(c.at), accessory: .plain)
                                if restoring == c.sha { ProgressView().padding(.trailing, 16) }
                            }
                        }
                        .disabled(restoring != nil)
                    }
                }
                .buttonStyle(.plain)
                .cardSurface()
                RKFootnote("Tap one to go back to it.")
            }
        }
        .pageHeader("History")
        .tkSheet()
        .task { await load() }
        .confirmationDialog("Go back to this point?", isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } }), titleVisibility: .visible) {
            Button("Go back") {
                if let c = confirm { Task { await restore(c) } }
                confirm = nil
            }
            Button("Cancel", role: .cancel) { confirm = nil }
        } message: {
            Text("The app goes back to how it was then. What you have now stays in History, so you can go forward again.")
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

/// What went wrong in builds and checks, in plain words.
struct ProblemsSheet: View {
    var slug: String?
    @Environment(AppModel.self) private var model
    @State private var items: [Problem] = []
    @State private var loading = true
    @State private var problem: String?

    var body: some View {
        RKForm {
            if loading || problem != nil || items.isEmpty {
                PageNote(text: loading ? nil : problem ?? "No problems. When a build or a check fails, it shows up here in plain words.", problem: problem != nil)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { i, p in
                        if i > 0 { RKDivider() }
                        VStack(alignment: .leading, spacing: 0) {
                            RKRow(icon: "alert", title: p.message, subtitle: about(p), accessory: .plain)
                        }
                    }
                }
                .cardSurface()
            }
        }
        .pageHeader("Problems")
        .tkSheet()
        .task {
            defer { loading = false }
            do { items = try await model.problems(slug: slug) }
            catch let e as FriendlyError { problem = e.message }
            catch { problem = "Rocket couldn't load the problems." }
        }
    }

    private func about(_ p: Problem) -> String {
        [slug == nil ? p.slug.flatMap { $0.isEmpty ? nil : model.project($0)?.name ?? $0 } : nil, HistorySheet.when(p.at)].compactMap { $0 }.joined(separator: ", ")
    }
}
