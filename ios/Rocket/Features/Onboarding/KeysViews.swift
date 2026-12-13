import SwiftUI
import RocketCore

/// One key field with Paste and Check (Check reads the model list or E2B's list: it costs nothing).
struct KeyField: View {
    var title: String
    var placeholder: String
    var help: String
    var icon: String = "key.fill"
    var tint: Color? = nil
    @Binding var value: String
    var stored: Bool
    var check: (String) async throws -> String

    @Environment(Appearance.self) private var appearance
    @State private var result: String?
    @State private var ok = false
    @State private var checking = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                IconTile(systemName: icon, size: 36, tint: tint)
                Text(title).font(.headline)
                Spacer(minLength: 8)
                if stored && value.isEmpty {
                    Label("Saved", systemImage: "lock.fill")
                        .font(.caption.weight(.bold)).foregroundStyle(.green)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Color.green.opacity(0.15), in: Capsule())
                }
            }
            Text(help).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                SecureField(stored ? "Saved on this iPhone. Paste to replace." : placeholder, text: $value)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .focused($focused)
                Button {
                    value = (UIPasteboard.general.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                } label: { Label("Paste", systemImage: "doc.on.clipboard") }
                    .buttonStyle(PillButtonStyle())
            }
            .fieldWell(focused: focused)
            HStack(spacing: 10) {
                Button {
                    Task {
                        checking = true
                        defer { checking = false }
                        do { result = try await check(value); ok = true }
                        catch { result = (error as? FriendlyError)?.message ?? "That didn't work."; ok = false }
                    }
                } label: {
                    if checking { ProgressView().controlSize(.small) } else { Label("Check this key", systemImage: "checkmark.shield") }
                }
                .buttonStyle(PillButtonStyle())
                .disabled(value.isEmpty || checking)
                if let result {
                    Label(result, systemImage: ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .font(.footnote.weight(.medium)).foregroundStyle(ok ? .green : .orange)
                }
            }
        }
        .card()
    }
}

struct KeysForm: View {
    @Environment(AppModel.self) private var model
    @State private var oneprovider = ""
    @State private var e2bKeys = ""
    @State private var e2bSandboxes = ""
    var buttonTitle: String
    var onSaved: () -> Void = {}

    var body: some View {
        VStack(spacing: 14) {
            KeyField(title: "OneProvider key", placeholder: "sk-…",
                     help: "Your AI key. Rocket lists its models, then tests chat, tools, pictures and how much one model can read.",
                     icon: "sparkles", value: $oneprovider, stored: Keychain.has(.oneproviderKey)) { key in
                let models = try await ModelCatalog(baseURL: "https://api.oneprovider.dev/v1", key: key).fetch()
                let conn = AIConnection(id: "oneprovider", preset: .custom, name: "OneProvider",
                                        baseURL: "https://api.oneprovider.dev/v1", wire: .openai)
                if let pick = ModelPick.builder(from: models) ?? models.first {
                    let r = await ModelProbe.run(connection: conn, key: key, model: pick, transport: URLSessionTransport())
                    await model.updateSettings("rocket: model test") { $0.markPlanOnly(pick.id, toolsWork: r.tools) }
                    return "Works: \(models.count) models. \(pick.id): \(r.summary)."
                }
                return "Works: \(models.count) models"
            }
            KeyField(title: "E2B key: keys project", placeholder: "e2b_…",
                     help: "From an E2B project called “keys”. Only this phone holds it. Rocket uses it to lock your other keys away as E2B Secrets and to start your build computer.",
                     icon: "lock.shield.fill", tint: .indigo, value: $e2bKeys, stored: Keychain.has(.e2bKeysProjectKey)) { key in
                try await E2BAPI(apiKey: key).check()
                return "Works"
            }
            KeyField(title: "E2B key: sandboxes project (optional now)", placeholder: "e2b_…",
                     help: "From a second E2B project called “sandboxes” that holds no secrets. Your build computer uses it to start previews. You can add it later in Settings.",
                     icon: "play.rectangle.fill", tint: .teal, value: $e2bSandboxes, stored: Keychain.has(.e2bSandboxesProjectKey)) { key in
                try await E2BAPI(apiKey: key).check()
                return "Works"
            }
            Button {
                model.saveKeys(oneprovider: oneprovider, e2bKeys: e2bKeys, e2bSandboxes: e2bSandboxes)
                oneprovider = ""; e2bKeys = ""; e2bSandboxes = ""
                onSaved()
            } label: { Label(buttonTitle, systemImage: "lock.fill") }
            .buttonStyle(AccentButtonStyle(enabled: canSave))
            .padding(.top, 4)
            .disabled(!canSave)
        }
    }

    private var canSave: Bool {
        (!oneprovider.isEmpty || Keychain.has(.oneproviderKey)) && (!e2bKeys.isEmpty || Keychain.has(.e2bKeysProjectKey))
    }
}

/// First launch, step 2.
struct KeysOnboardingView: View {
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    OnboardingProgress(step: 2)
                    if model.welcomeBack {
                        ScreenHeader(icon: "hand.wave.fill", title: "Welcome back",
                                     subtitle: "Enter your OneProvider and E2B keys again. Everything else (projects, roadmaps and chats) comes back from your private rocket-data.")
                    } else {
                        ScreenHeader(icon: "key.fill", title: "Your keys",
                                     subtitle: "They go into this phone's Keychain and never into any repository, chat or log.")
                    }
                    KeysForm(buttonTitle: "Save keys")
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(GlowBackground())
            .toolbarVisibility(.hidden, for: .navigationBar)
        }
    }
}

/// "Step 2 of 4" dots at the top of each first-launch screen.
struct OnboardingProgress: View {
    var step: Int
    var total = 3
    @Environment(Appearance.self) private var appearance

    var body: some View {
        HStack(spacing: 6) {
            ForEach(1...total, id: \.self) { i in
                Capsule().fill(i <= step ? AnyShapeStyle(appearance.accentGradient) : AnyShapeStyle(Color.secondary.opacity(0.25)))
                    .frame(width: i == step ? 26 : 8, height: 8)
            }
            Text("Step \(step) of \(total)").font(.caption.weight(.semibold)).foregroundStyle(.secondary).padding(.leading, 6)
        }
        .accessibilityElement(children: .combine)
    }
}

/// First launch, step 3: hard limits at the source, tap by tap (rule 55).
struct SourceLimitsView: View {
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    OnboardingProgress(step: 3)
                    ScreenHeader(icon: "shield.lefthalf.filled", title: "Hard limits",
                                 subtitle: "Set two limits with the companies themselves. Then even a bug in Rocket can't spend more.")
                    limitCard(icon: "sparkles", tint: nil, title: "OneProvider key limit", steps: [
                        "Open OneProvider's cabinet and go to your API keys.",
                        "Tap your key, then set its spend limit.",
                        "This limit is for the key's whole life, not each month, so set it a bit above what you expect to spend over a few months.",
                    ], button: "Open OneProvider", url: "https://oneprovider.dev")
                    limitCard(icon: "lock.shield.fill", tint: .indigo, title: "E2B spending limit", steps: [
                        "Open the E2B dashboard and go to Billing (or Usage).",
                        "Set a spending limit a little above what you expect Rocket to use, so Rocket's own stop always fires first.",
                        "If E2B ever stops because of it, Rocket tells you and your build carries on once E2B works again.",
                    ], button: "Open E2B", url: "https://e2b.dev/dashboard")
                    Button {
                        Task { await model.updateSettings("rocket: source limits set") { $0.sourceLimitsConfirmed = true } }
                    } label: { Label("I've set both limits", systemImage: "checkmark.seal.fill") }
                    .buttonStyle(AccentButtonStyle())
                    .padding(.top, 4)
                }
                .padding(20)
            }
            .background(GlowBackground())
            .toolbarVisibility(.hidden, for: .navigationBar)
        }
    }

    private func limitCard(icon: String, tint: Color?, title: String, steps: [String], button: String, url: String) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                IconTile(systemName: icon, size: 36, tint: tint)
                Text(title).font(.headline)
            }
            ForEach(Array(steps.enumerated()), id: \.offset) { i, s in
                HStack(alignment: .top, spacing: 10) {
                    Text("\(i + 1)").font(.caption.bold()).foregroundStyle(appearance.accentText)
                        .frame(width: 24, height: 24).background(appearance.accentColor.opacity(0.16), in: Circle())
                    Text(s).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                }
            }
            Button { openURL(URL(string: url)!) } label: { Label(button, systemImage: "arrow.up.right") }
                .buttonStyle(SecondaryButtonStyle())
        }
        .card()
    }
}
