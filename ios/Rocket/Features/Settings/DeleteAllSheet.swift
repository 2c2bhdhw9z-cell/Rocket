import SwiftUI
import RocketCore

/// Delete all my data: shows exactly what goes, needs DELETE typed, then reports what's gone and anything left.
struct DeleteAllSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var plan: WipePlan?
    @State private var typed = ""
    @State private var running: String?
    @State private var outcome: WipeOutcome?
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            Form {
                if let outcome {
                    Section { Text(outcome.summary) } footer: { Text("When you close this, Rocket clears this iPhone and goes back to sign-in.") }
                    if !outcome.left.isEmpty {
                        Section("Still there") {
                            ForEach(outcome.left, id: \.what) { l in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(l.what)
                                    Text(l.why).font(.footnote).foregroundStyle(.secondary)
                                    if let u = l.link { Link("Open it", destination: u).font(.footnote) }
                                }
                            }
                        }
                    }
                } else if let plan {
                    Section {
                        ForEach(plan.lines, id: \.self) { Label($0, systemImage: "trash").font(.subheadline) }
                    } header: { Text("This deletes") } footer: {
                        Text("It can't be undone. Your GitHub, \(BuildComputer.machineURLSet ? "Fly.io" : "E2B"), OneProvider and Supabase accounts stay; only what Rocket made in them goes. Keys you made at those services stay valid until you remove them there.")
                    }
                    Section {
                        TextField("Type \(WipePlan.confirmWord) to confirm", text: $typed)
                            .textInputAutocapitalization(.characters).autocorrectionDisabled()
                            .accessibilityIdentifier("wipeConfirm")
                        Button(role: .destructive) { run(plan) } label: {
                            if let running { HStack { ProgressView(); Text(running) } } else { Text("Delete everything") }
                        }
                        .disabled(!WipePlan.confirmed(typed) || running != nil)
                    }
                } else if let problem {
                    Section { Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange) }
                } else {
                    Section { HStack { ProgressView(); Text("Finding everything Rocket made…").foregroundStyle(.secondary) } }
                }
            }
            .navigationTitle("Delete all my data")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(outcome == nil ? "Cancel" : "Done") { dismiss() }.disabled(running != nil)
                }
            }
            .task {
                do { plan = try await model.wipePlan() }
                catch { problem = (error as? FriendlyError)?.message ?? error.localizedDescription }
            }
        }
        .interactiveDismissDisabled(running != nil)
        .onDisappear { if outcome != nil, !model.demo { model.wipePhone() } }
    }

    private func run(_ plan: WipePlan) {
        running = "Starting…"
        Task {
            let o = await model.deleteAllMyData(plan) { running = $0 }
            running = nil
            outcome = o
        }
    }
}
