import SwiftUI
import RocketCore

/// Delete all my data: shows exactly what goes, needs DELETE typed, then reports what's gone and anything left.
struct DeleteAllSheet: View {
    @Environment(AppModel.self) private var model
    @State private var plan: WipePlan?
    @State private var typed = ""
    @State private var running: String?
    @State private var outcome: WipeOutcome?
    @State private var problem: String?
    @FocusState private var focused: Bool

    var body: some View {
        RKForm {
            if let outcome {
                RKSection { Text(outcome.summary) } footer: { Text("When you close this, Rocket clears this iPhone and goes back to sign-in.") }
                if !outcome.left.isEmpty {
                    RKSection("Still there") {
                        ForEach(outcome.left, id: \.what) { l in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(l.what)
                                Text(l.why).tkFont(14.5).foregroundStyle(Color.soft)
                                if let u = l.link { Link("Open it", destination: u).tkFont(15, weight: .semibold).foregroundStyle(Color.ink) }
                            }
                        }
                    }
                }
            } else if let plan {
                RKSection {
                    ForEach(plan.lines, id: \.self) { Label($0, ic: "trash") }
                } header: { Text("This goes") } footer: {
                    Text("It can't be undone. Your GitHub, \(BuildComputer.machineURLSet ? "Fly.io" : "E2B"), OneProvider and Supabase accounts stay; only what Rocket made in them goes. Keys you made there keep working until you remove them there.")
                }
                TextField("Type \(WipePlan.confirmWord) to confirm", text: $typed)
                    .tkFont(17).textInputAutocapitalization(.characters).autocorrectionDisabled()
                    .focused($focused).fieldWell(focused: focused)
                    .accessibilityIdentifier("wipeConfirm")
                Button { run(plan) } label: {
                    if let running { HStack(spacing: 10) { ProgressView(); Text(running) } } else { Text("Delete everything") }
                }
                .buttonStyle(SecondaryButtonStyle(tint: .bad))
                .disabled(!WipePlan.confirmed(typed) || running != nil)
            } else {
                PageNote(text: problem, problem: true)
            }
        }
        .pageHeader("Delete all my data", leading: running == nil ? .close : .none)
        .tkSheet()
        .task {
            do { plan = try await model.wipePlan() }
            catch { problem = (error as? FriendlyError)?.message ?? error.localizedDescription }
        }
        .interactiveDismissDisabled(running != nil)
        .onDisappear { if outcome != nil, !model.demo { model.wipePhone() } }
    }

    private func run(_ plan: WipePlan) {
        focused = false
        running = "Starting…"
        Task {
            let o = await model.deleteAllMyData(plan) { running = $0 }
            running = nil
            outcome = o
        }
    }
}
