import SwiftUI
import RocketCore

/// One key: what it is, the field with Paste, and Check with its answer right under it.
/// Check reads the model list or E2B's list, so it costs nothing.
struct KeyField: View {
    var title: String
    var subtitle: String
    var placeholder: String
    var help: String
    @Binding var value: String
    var stored: Bool
    var check: (String) async throws -> String

    @State private var result: String?
    @State private var ok = false
    @State private var checking = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).tkFont(17, weight: .semibold).foregroundStyle(Color.ink)
                Text(subtitle).tkFont(15).foregroundStyle(Color.soft)
                Spacer(minLength: 8)
                if stored && value.isEmpty { Text("Saved").tkFont(15).foregroundStyle(Color.good) }
            }
            HStack(spacing: 8) {
                SecureField(stored ? "Paste to replace it" : placeholder, text: $value)
                    .tkFont(17).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .focused($focused)
                if value.isEmpty {
                    Button("Paste") { value = (UIPasteboard.general.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }.buttonStyle(PillButtonStyle())
                } else {
                    Button { Task { await run() } } label: { if checking { ProgressView().controlSize(.small) } else { Text("Check") } }
                        .buttonStyle(PillButtonStyle()).disabled(checking)
                }
            }
            .fieldWell(focused: focused)
            if let result { QuietNote(text: result, ic: ok ? "done" : "alert", color: ok ? .good : .need).transition(.opacity) }
            Text(help).tkFont(14).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true)
        }
        .card()
        .animation(.snappy, value: result)
        .onChange(of: value) { result = nil }
    }

    private func run() async {
        checking = true
        defer { checking = false }
        do { result = try await check(value); ok = true }
        catch { result = (error as? FriendlyError)?.message ?? "That didn't work."; ok = false }
    }
}

/// Your keys, with Save pinned at the bottom. `top` goes above them (a first step's intro).
struct KeysForm<Top: View>: View {
    var buttonTitle: String
    var onSaved: () -> Void
    var top: () -> Top
    @Environment(AppModel.self) private var model
    @State private var oneprovider = ""
    @State private var e2bKeys = ""
    @State private var e2bSandboxes = ""

    init(buttonTitle: String, onSaved: @escaping () -> Void = {}, @ViewBuilder top: @escaping () -> Top) {
        self.buttonTitle = buttonTitle; self.onSaved = onSaved; self.top = top
    }

    var body: some View {
        RKForm {
            top()
            KeyField(title: "OneProvider", subtitle: "Your AI key", placeholder: "sk-…",
                     help: "It pays for the AI. It's kept in this iPhone's Keychain and never put in a repository, chat or log.",
                     value: $oneprovider, stored: Keychain.has(.oneproviderKey)) { key in
                let models = try await ModelCatalog(baseURL: "https://api.oneprovider.dev/v1", key: key).fetch()
                let conn = AIConnection(id: "oneprovider", preset: .custom, name: "OneProvider",
                                        baseURL: "https://api.oneprovider.dev/v1", wire: .openai)
                if let pick = ModelPick.builder(from: models) ?? models.first {
                    let r = await ModelProbe.run(connection: conn, key: key, model: pick, transport: URLSessionTransport())
                    await model.updateSettings("rocket: model test") { $0.markPlanOnly(pick.id, toolsWork: r.tools) }
                    return "It works, with \(models.count) models.\n\(ModelName.pretty(pick.id)): \(r.summary)."
                }
                return "It works, with \(models.count) models."
            }
            // Rocket's computer on Fly.io has its keys already: no E2B keys to add.
            if !BuildComputer.machineURLSet {
                KeyField(title: "E2B", subtitle: "Keys project", placeholder: "e2b_…",
                         help: "From an E2B project called “keys”. Rocket uses it to lock your other keys away and to start your build computer.",
                         value: $e2bKeys, stored: Keychain.has(.e2bKeysProjectKey)) { key in
                    try await E2BAPI(apiKey: key).check()
                    return "It works."
                }
                KeyField(title: "E2B", subtitle: "Sandboxes project, optional", placeholder: "e2b_…",
                         help: "From a second E2B project called “sandboxes” with no secrets in it. Your build computer uses it to start previews.",
                         value: $e2bSandboxes, stored: Keychain.has(.e2bSandboxesProjectKey)) { key in
                    try await E2BAPI(apiKey: key).check()
                    return "It works."
                }
            }
        }
        .safeAreaBar(edge: .bottom) {
            Button(buttonTitle) {
                model.saveKeys(oneprovider: oneprovider, e2bKeys: e2bKeys, e2bSandboxes: e2bSandboxes)
                oneprovider = ""; e2bKeys = ""; e2bSandboxes = ""
                onSaved()
            }
            .buttonStyle(AccentButtonStyle())
            .disabled(!canSave)
            .padding(.horizontal, 16).padding(.vertical, 8)
        }
    }

    private var canSave: Bool {
        (!oneprovider.isEmpty || Keychain.has(.oneproviderKey)) && (BuildComputer.machineURLSet || !e2bKeys.isEmpty || Keychain.has(.e2bKeysProjectKey))
    }
}

extension KeysForm where Top == EmptyView {
    init(buttonTitle: String, onSaved: @escaping () -> Void = {}) {
        self.init(buttonTitle: buttonTitle, onSaved: onSaved, top: { EmptyView() })
    }
}

/// The top of a first step: which step it is, a title and one line.
struct StepIntro: View {
    var step: Int
    var title: String
    var text: String
    private let total = 3

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                ForEach(1...total, id: \.self) { i in
                    Capsule().fill(Color.ink.opacity(i <= step ? 1 : 0.18)).frame(width: i == step ? 26 : 8, height: 6)
                }
            }
            .accessibilityElement(children: .ignore).accessibilityLabel("Step \(step) of \(total)")
            .padding(.bottom, 8)
            BigTitle(title).padding(.horizontal, -6)
            Text(text).tkFont(17).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 6).padding(.top, 20).padding(.bottom, 8)
    }
}

/// First launch, step 2.
struct KeysOnboardingView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        KeysForm(buttonTitle: "Save", top: {
            StepIntro(step: 2, title: model.welcomeBack ? "Welcome back" : "Your AI key",
                      text: model.welcomeBack ? "Enter your key again. Your apps and chats come back by themselves." : "Rocket's AI runs on your own OneProvider account.")
        })
        .tkPage()
    }
}

/// First launch, step 3: a hard limit where the money is.
struct SourceLimitsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL

    var body: some View {
        RKForm {
            StepIntro(step: 3, title: "A hard limit", text: "Set it with the company itself. Then even a bug in Rocket can't spend more.")
            limit("OneProvider", steps: [
                "Open OneProvider and go to your API keys.",
                "Tap your key, then set its spend limit.",
                "The limit is for the key's whole life, not each month, so set it a bit above what you expect to spend over a few months.",
            ], url: "https://oneprovider.dev")
            // Rocket's computer on Fly.io isn't on E2B: one limit only.
            if !BuildComputer.machineURLSet {
                limit("E2B", steps: [
                    "Open the E2B dashboard and go to Billing (or Usage).",
                    "Set a spending limit a little above what you expect Rocket to use, so Rocket's own stop always comes first.",
                    "If E2B ever stops because of it, Rocket tells you, and your build carries on once E2B works again.",
                ], url: "https://e2b.dev/dashboard")
            }
        }
        .safeAreaBar(edge: .bottom) {
            Button(BuildComputer.machineURLSet ? "I've set the limit" : "I've set both limits") {
                Task { await model.updateSettings("rocket: source limits set") { $0.sourceLimitsConfirmed = true } }
            }
            .buttonStyle(AccentButtonStyle())
            .padding(.horizontal, 16).padding(.vertical, 8)
        }
        .tkPage()
    }

    private func limit(_ name: String, steps: [String], url: String) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            NumberedSteps(steps: steps)
            Button("Open \(name)") { openURL(URL(string: url)!) }.buttonStyle(SecondaryButtonStyle())
        }
        .card()
    }
}
