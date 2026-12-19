import SwiftUI
import RocketCore

/// One key: what it is, where it goes, the field with Paste, Check, and the result on its own line under it.
/// Check reads the model list or E2B's list, so it costs nothing.
struct KeyField: View {
    var title: String
    var subtitle: String
    var placeholder: String
    var help: String
    var icon: String = "key"
    @Binding var value: String
    var stored: Bool
    var check: (String) async throws -> String

    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme
    @State private var result: String?
    @State private var ok = false
    @State private var checking = false
    @FocusState private var focused: Bool

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.system(size: 18, weight: .regular)).foregroundStyle(t.text)
                    .frame(width: 42, height: 42)
                    .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(t.text.opacity(t.dark ? 0.09 : 0.06)))
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).tkFont(17, weight: .semibold).foregroundStyle(t.text)
                    Text(subtitle).tkFont(13).foregroundStyle(t.secondary)
                }
                Spacer(minLength: 8)
                if stored && value.isEmpty {
                    Label("Saved", systemImage: "lock.fill")
                        .tkFont(12, weight: .bold).foregroundStyle(.green)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Color.green.opacity(0.15), in: Capsule())
                }
            }
            Text(help).tkFont(14).foregroundStyle(t.secondary).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                SecureField(stored ? "Saved. Paste to replace." : placeholder, text: $value)
                    .tkFont(16)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .focused($focused)
                Button {
                    value = (UIPasteboard.general.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    result = nil
                } label: { Label("Paste", systemImage: "doc.on.clipboard") }
                    .buttonStyle(PillButtonStyle())
            }
            .padding(.leading, 14).padding(.trailing, 6)
            .frame(minHeight: 52)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(t.text.opacity(t.dark ? 0.07 : 0.045)))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(focused ? t.text.opacity(0.5) : Color.clear, lineWidth: 1))
            Button {
                Task {
                    checking = true
                    defer { checking = false }
                    do { result = try await check(value); ok = true }
                    catch { result = (error as? FriendlyError)?.message ?? "That didn't work."; ok = false }
                }
            } label: {
                if checking {
                    HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Checking…") }
                } else {
                    Label("Check this key", systemImage: "checkmark.shield")
                }
            }
            .buttonStyle(PillButtonStyle())
            .disabled(value.isEmpty || checking)
            if let result {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(ok ? Color.green : Color.orange)
                    Text(result).tkFont(14, weight: .medium).foregroundStyle(t.text)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill((ok ? Color.green : Color.orange).opacity(0.12)))
                .transition(.opacity)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(t.surface))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(t.hairline, lineWidth: 0.5))
        .animation(.snappy, value: result)
    }
}

/// The three keys, scrolling, with Save pinned at the bottom. `top` goes above the keys (a step's intro).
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
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                top()
                KeyField(title: "OneProvider", subtitle: "Your AI key", placeholder: "sk-…",
                         help: "Rocket lists its models, then checks one can chat, use tools, see pictures and how much it can read.",
                         icon: "sparkles", value: $oneprovider, stored: Keychain.has(.oneproviderKey)) { key in
                    let models = try await ModelCatalog(baseURL: "https://api.oneprovider.dev/v1", key: key).fetch()
                    let conn = AIConnection(id: "oneprovider", preset: .custom, name: "OneProvider",
                                            baseURL: "https://api.oneprovider.dev/v1", wire: .openai)
                    if let pick = ModelPick.builder(from: models) ?? models.first {
                        let r = await ModelProbe.run(connection: conn, key: key, model: pick, transport: URLSessionTransport())
                        await model.updateSettings("rocket: model test") { $0.markPlanOnly(pick.id, toolsWork: r.tools) }
                        return "Works. \(models.count) models.\n\(ModelName.pretty(pick.id)): \(r.summary)."
                    }
                    return "Works. \(models.count) models."
                }
                // Rocket's computer on Fly.io has its keys already: no E2B keys to add.
                if !BuildComputer.machineURLSet {
                    KeyField(title: "E2B", subtitle: "Keys project", placeholder: "e2b_…",
                             help: "From an E2B project called “keys”. Only this iPhone holds it. Rocket uses it to lock your other keys away and to start your build computer.",
                             icon: "lock.shield", value: $e2bKeys, stored: Keychain.has(.e2bKeysProjectKey)) { key in
                        try await E2BAPI(apiKey: key).check()
                        return "Works."
                    }
                    KeyField(title: "E2B", subtitle: "Sandboxes project · optional", placeholder: "e2b_…",
                             help: "From a second E2B project called “sandboxes” that holds no secrets. Your build computer uses it to start previews. You can add it later in Settings.",
                             icon: "play.rectangle", value: $e2bSandboxes, stored: Keychain.has(.e2bSandboxesProjectKey)) { key in
                        try await E2BAPI(apiKey: key).check()
                        return "Works."
                    }
                }
            }
            .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaBar(edge: .bottom) {
            VStack(spacing: 6) {
                Button {
                    model.saveKeys(oneprovider: oneprovider, e2bKeys: e2bKeys, e2bSandboxes: e2bSandboxes)
                    oneprovider = ""; e2bKeys = ""; e2bSandboxes = ""
                    onSaved()
                } label: { Label(buttonTitle, systemImage: "lock.fill") }
                .buttonStyle(AccentButtonStyle(enabled: canSave))
                .disabled(!canSave)
                if !canSave {
                    Text(BuildComputer.machineURLSet ? "Add your OneProvider key to carry on." : "Add your OneProvider key and the E2B keys-project key to carry on.")
                        .tkFont(12).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
            }
            .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 8)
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

/// The intro at the top of a first-launch step: the step dots and one calm line.
struct StepIntro: View {
    var step: Int
    var text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            OnboardingProgress(step: step)
            Text(text).tkFont(16).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 4).padding(.bottom, 6)
    }
}

/// First launch, step 2.
struct KeysOnboardingView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationStack {
            KeysForm(buttonTitle: "Save keys", top: {
                StepIntro(step: 2, text: model.welcomeBack
                    ? (BuildComputer.machineURLSet ? "Enter your OneProvider key again. Everything else (projects, roadmaps and chats) comes back from your private rocket-data and Rocket's computer." : "Enter your OneProvider and E2B keys again. Everything else (projects, roadmaps and chats) comes back from your private rocket-data.")
                    : "It goes into this iPhone's Keychain and never into any repository, chat or log.")
            })
            .pageHeader(model.welcomeBack ? "Welcome back" : "Your keys")
            .tkPage()
        }
    }
}

/// "Step 2 of 3" at the top of each first-launch screen.
struct OnboardingProgress: View {
    var step: Int
    var total = 3

    var body: some View {
        HStack(spacing: 6) {
            ForEach(1...total, id: \.self) { i in
                Capsule().fill(i <= step ? Color.primary : Color.primary.opacity(0.18))
                    .frame(width: i == step ? 26 : 8, height: 6)
            }
            Text("Step \(step) of \(total)").tkFont(13, weight: .semibold).foregroundStyle(.secondary).padding(.leading, 6)
        }
        .accessibilityElement(children: .combine)
    }
}

/// First launch, step 3: hard limits at the source, tap by tap (rule 55).
struct SourceLimitsView: View {
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    StepIntro(step: 3, text: BuildComputer.machineURLSet ? "Set a spend limit on your OneProvider key. Then even a bug in Rocket can't spend more." : "Set two limits with the companies themselves. Then even a bug in Rocket can't spend more.")
                    limitCard(icon: "sparkles", title: "OneProvider", subtitle: "Key spend limit", steps: [
                        "Open OneProvider's cabinet and go to your API keys.",
                        "Tap your key, then set its spend limit.",
                        "This limit is for the key's whole life, not each month, so set it a bit above what you expect to spend over a few months.",
                    ], button: "Open OneProvider", url: "https://oneprovider.dev")
                    // Rocket's computer on Fly.io isn't on E2B: one limit only.
                    if !BuildComputer.machineURLSet {
                    limitCard(icon: "lock.shield", title: "E2B", subtitle: "Spending limit", steps: [
                        "Open the E2B dashboard and go to Billing (or Usage).",
                        "Set a spending limit a little above what you expect Rocket to use, so Rocket's own stop always fires first.",
                        "If E2B ever stops because of it, Rocket tells you and your build carries on once E2B works again.",
                    ], button: "Open E2B", url: "https://e2b.dev/dashboard")
                    }
                }
                .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 20)
            }
            .scrollIndicators(.hidden)
            .safeAreaBar(edge: .bottom) {
                Button {
                    Task { await model.updateSettings("rocket: source limits set") { $0.sourceLimitsConfirmed = true } }
                } label: { Label(BuildComputer.machineURLSet ? "I've set the limit" : "I've set both limits", systemImage: "checkmark.seal.fill") }
                .buttonStyle(AccentButtonStyle())
                .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 8)
            }
            .pageHeader("Hard limits")
            .tkPage()
        }
    }

    private func limitCard(icon: String, title: String, subtitle: String, steps: [String], button: String, url: String) -> some View {
        let t = TK(scheme: scheme, appearance: appearance)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.system(size: 18, weight: .regular)).foregroundStyle(t.text)
                    .frame(width: 42, height: 42)
                    .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(t.text.opacity(t.dark ? 0.09 : 0.06)))
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).tkFont(17, weight: .semibold).foregroundStyle(t.text)
                    Text(subtitle).tkFont(13).foregroundStyle(t.secondary)
                }
            }
            ForEach(Array(steps.enumerated()), id: \.offset) { i, s in
                HStack(alignment: .top, spacing: 12) {
                    Text("\(i + 1)").tkFont(13, weight: .bold).foregroundStyle(t.text)
                        .frame(width: 26, height: 26).background(Circle().fill(t.text.opacity(0.1)))
                    Text(s).tkFont(15).foregroundStyle(t.text.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
                }
            }
            Button { openURL(URL(string: url)!) } label: { Label(button, systemImage: "arrow.up.right") }
                .buttonStyle(SecondaryButtonStyle())
                .padding(.top, 2)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(t.surface))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(t.hairline, lineWidth: 0.5))
    }
}
