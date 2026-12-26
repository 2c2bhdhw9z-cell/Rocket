import SwiftUI
import RocketCore

/// Old deleted apps: apps deleted before Delete also erased their code. Pick which to erase for good.
struct LeftoversSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var list: [Leftover]?
    @State private var chosen: Set<String> = []
    @State private var confirming = false
    @State private var running: String?
    @State private var erased = 0
    @State private var failures: [String] = []
    @State private var problem: String?

    private var picked: [Leftover] { (list ?? []).filter { chosen.contains($0.slug) } }

    var body: some View {
        RKForm {
            if let problem {
                QuietNote(text: problem).padding(.horizontal, 6)
                if model.signInEnded {
                    Button("Sign in again") { dismiss(); model.signInAgain() }.buttonStyle(AccentButtonStyle())
                } else {
                    Button("Try again") { self.problem = nil; Task { await load() } }.buttonStyle(SecondaryButtonStyle())
                }
            } else if let list {
                if erased > 0 { QuietNote(text: "Erased \(erased) \(erased == 1 ? "app" : "apps").", ic: "done", color: .good).padding(.horizontal, 6) }
                if !failures.isEmpty { RKSection("Still there") { ForEach(failures, id: \.self) { Text($0) } } }
                if list.isEmpty {
                    if erased == 0 { EmptyStateCard(icon: "trash", title: "Nothing left", text: "Nothing is left from apps you deleted.") }
                } else {
                    RKFootnote("You deleted these apps, but their code is still in your storage. Turn on the ones to erase.")
                    RKSection {
                        ForEach(list) { l in
                            Toggle(l.name, isOn: Binding(get: { chosen.contains(l.slug) },
                                                         set: { if $0 { chosen.insert(l.slug) } else { chosen.remove(l.slug) } }))
                        }
                    }
                    .disabled(running != nil)
                    Button { confirming = true } label: {
                        if let running { HStack(spacing: 10) { ProgressView(); Text(running) } } else { Text(picked.isEmpty ? "Erase" : "Erase \(picked.count) \(picked.count == 1 ? "app" : "apps")") }
                    }
                    .buttonStyle(SecondaryButtonStyle(tint: .bad))
                    .disabled(picked.isEmpty || running != nil)
                    .accessibilityIdentifier("eraseLeftovers")
                    Button(chosen.count == list.count ? "Turn all off" : "Turn all on") {
                        chosen = chosen.count == list.count ? [] : Set(list.map(\.slug))
                    }
                    .buttonStyle(TextButtonStyle())
                    .disabled(running != nil)
                }
            } else {
                PageNote()
            }
        }
        .pageHeader("Old deleted apps", leading: running == nil ? .close : .none)
        .tkSheet()
        .confirmationDialog("Erase \(picked.count) \(picked.count == 1 ? "app" : "apps") for good?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Erase", role: .destructive) { erase() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Their code can't be brought back. Your other apps aren't touched.") }
        .task { await load() }
        .interactiveDismissDisabled(running != nil)
    }

    private func load() async {
        do { list = try await model.leftovers(); problem = nil }
        catch { problem = (error as? FriendlyError)?.message ?? error.localizedDescription }
    }

    private func erase() {
        let going = picked
        running = "Starting…"
        Task {
            let left = await model.eraseLeftovers(going) { running = $0 }
            let stuck = Set(left.map { $0.0.slug })
            failures = left.map { "\($0.0.name): \($0.1)" }
            erased += going.count - left.count
            list?.removeAll { l in going.contains(l) && !stuck.contains(l.slug) }
            chosen = stuck
            running = nil
        }
    }
}
