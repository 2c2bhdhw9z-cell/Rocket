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
        NavigationStack {
            Form {
                if let problem {
                    Section {
                        Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        if model.signInEnded {
                            Button("Sign in again") { dismiss(); model.signInAgain() }
                        } else {
                            Button("Try again") { self.problem = nil; Task { await load() } }
                        }
                    }
                } else if let list {
                    if erased > 0 { Section { Label("Erased \(erased) \(erased == 1 ? "app" : "apps").", systemImage: "checkmark.circle.fill") } }
                    if !failures.isEmpty {
                        Section("Still there") { ForEach(failures, id: \.self) { Text($0).font(.subheadline) } }
                    }
                    if list.isEmpty {
                        if erased == 0 { Section { Text("Nothing is left from apps you deleted.").foregroundStyle(.secondary) } }
                    } else {
                        Section {
                            ForEach(list) { l in
                                Toggle(l.name, isOn: Binding(get: { chosen.contains(l.slug) },
                                                             set: { if $0 { chosen.insert(l.slug) } else { chosen.remove(l.slug) } }))
                            }
                        } footer: { Text("You deleted these apps, but their code is still in your storage. Turn on the ones to erase.") }
                        .disabled(running != nil)
                        Section {
                            Button(chosen.count == list.count ? "Turn all off" : "Turn all on") {
                                chosen = chosen.count == list.count ? [] : Set(list.map(\.slug))
                            }
                            .disabled(running != nil)
                            Button(role: .destructive) { confirming = true } label: {
                                if let running { HStack { ProgressView(); Text(running) } } else { Text("Erase \(picked.count) \(picked.count == 1 ? "app" : "apps")") }
                            }
                            .disabled(picked.isEmpty || running != nil)
                            .accessibilityIdentifier("eraseLeftovers")
                        }
                    }
                } else {
                    Section { HStack { ProgressView(); Text("Looking for old apps…").foregroundStyle(.secondary) } }
                }
            }
            .navigationTitle("Old deleted apps")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() }.disabled(running != nil) }
            }
            .confirmationDialog("Erase \(picked.count) \(picked.count == 1 ? "app" : "apps") for good?", isPresented: $confirming, titleVisibility: .visible) {
                Button("Erase", role: .destructive) { erase() }
                Button("Cancel", role: .cancel) {}
            } message: { Text("Their code can't be brought back. Your other apps aren't touched.") }
            .task { await load() }
        }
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
