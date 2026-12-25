import SwiftUI
import RocketCore

/// First launch, step 1: sign in with GitHub (GitHub App device flow, rule 42/50).
/// The welcome picture and the promise in the middle, Continue with GitHub pinned at the bottom.
struct SignInView: View {
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.openURL) private var openURL
    /// Sideways the screen is short, so the welcome picture steps aside.
    @Environment(\.verticalSizeClass) private var verticalSize

    @State private var showSetup = false
    @State private var showToken = false
    @State private var copied = false
    @FocusState private var idFocused: Bool
    @State private var showCustomId = false

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            WithTK { t in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if model.deviceCode == nil && verticalSize != .compact {
                            WelcomeFan().padding(.bottom, 34)
                        }
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(spacing: 4) {
                                RocketMark(size: 34)
                                Text("Rocket").tkFont(20, weight: .bold).foregroundStyle(t.text)
                            }
                            Text("Say the app.\nGet the app.")
                                .font(.system(size: 44, weight: .heavy)).kerning(-1)
                                .foregroundStyle(t.text)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityAddTraits(.isHeader)
                            Text(model.canPutOffSignIn ? "Sign in to GitHub again to carry on. Your apps and chats stay on this iPhone."
                                 : "Describe it in a chat. Rocket builds it and keeps it in your own GitHub.")
                                .tkFont(17).foregroundStyle(t.secondary).fixedSize(horizontal: false, vertical: true)
                        }

                        if let code = model.deviceCode {
                            codeCard(t, code).padding(.top, 26)
                        } else if model.githubClientId != AppModel.builtInClientId || showCustomId {
                            clientIdCard(t).padding(.top, 22)
                        }

                        VStack(alignment: .leading, spacing: 10) {
                            if !model.signInProblem.isEmpty {
                                Label(model.signInProblem, systemImage: "exclamationmark.triangle.fill")
                                    .tkFont(14).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                                    .accessibilityIdentifier("signInProblem")
                            }
                            if model.finishingSignIn && !model.busy {
                                HStack(spacing: 10) { ProgressView(); Text("Signed in. Finishing up…").tkFont(15) }
                            }
                            if model.busy {
                                HStack(spacing: 10) { ProgressView(); Text("Opening your private rocket-data…").tkFont(15) }
                            }
                        }
                        .padding(.top, 18)
                    }
                    .padding(.horizontal, 24).padding(.top, 8).padding(.bottom, 12)
                }
                .defaultScrollAnchor(.center, for: .alignment)
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
                .safeAreaBar(edge: .bottom) {
                    if model.deviceCode == nil {
                        VStack(spacing: 2) {
                            Button { Task { await model.beginSignIn() } } label: {
                                HStack(spacing: 10) {
                                    Image("logo-github").renderingMode(.template).resizable().scaledToFit().frame(width: 20, height: 20)
                                    Text("Continue with GitHub")
                                }
                            }
                            .buttonStyle(AccentButtonStyle(enabled: idValid && !model.busy))
                            .disabled(!idValid || model.busy)
                            Button { showToken = true } label: {
                                Text("Use a token instead").tkFont(15, weight: .medium).foregroundStyle(t.secondary)
                                    .frame(maxWidth: .infinity, minHeight: 46)
                            }
                            .buttonStyle(.plain)
                            if model.canPutOffSignIn {
                                Button { model.putOffSignIn() } label: {
                                    Text("Not now").tkFont(15, weight: .medium).foregroundStyle(t.secondary)
                                        .frame(maxWidth: .infinity, minHeight: 46)
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("notNow")
                            }
                        }
                        .padding(.horizontal, 24).padding(.top, 8).padding(.bottom, 4)
                    }
                }
                .tkPage()
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showSetup) { GitHubAppSetupSheet() }
            .sheet(isPresented: $showToken) { TokenSheet(showCustomId: $showCustomId) }
        }
    }

    private var idValid: Bool {
        if case .success = GitHubClientID.validate(model.githubClientId) { return true }
        return false
    }

    /// Only when you use your own GitHub App: its Client ID, with the tap-by-tap help.
    private func clientIdCard(_ t: TK) -> some View {
        @Bindable var model = model
        return VStack(alignment: .leading, spacing: 12) {
            Text("Your GitHub App's Client ID").tkFont(15, weight: .semibold).foregroundStyle(t.text)
            TextField("Iv23li…", text: $model.githubClientId)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .font(.body.monospaced())
                .focused($idFocused)
                .padding(.horizontal, 14).frame(minHeight: 50)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(t.text.opacity(t.dark ? 0.07 : 0.045)))
                .accessibilityIdentifier("clientId")
            if case .failure(let e) = GitHubClientID.validate(model.githubClientId), !model.githubClientId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Label(e.message, systemImage: "exclamationmark.triangle.fill").tkFont(13).foregroundStyle(.orange)
            }
            Button { showSetup = true } label: {
                Label("How do I get this? 2 minutes, tap by tap", systemImage: "questionmark.circle")
                    .tkFont(14, weight: .semibold).foregroundStyle(t.text)
            }
            .buttonStyle(.plain)
            .frame(minHeight: 40)
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(t.surface))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(t.hairline, lineWidth: 0.5))
    }

    private func codeCard(_ t: TK, _ code: DeviceCode) -> some View {
        VStack(spacing: 16) {
            Text("Enter this code on GitHub").tkFont(17, weight: .semibold).foregroundStyle(t.text)
            Text(code.userCode)
                .font(.system(size: 40, weight: .bold, design: .monospaced))
                .kerning(4)
                .foregroundStyle(t.text)
                .textSelection(.enabled)
                .minimumScaleFactor(0.6).lineLimit(1)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(t.text.opacity(t.dark ? 0.08 : 0.05)))
            Button {
                UIPasteboard.general.string = code.userCode
                copied = true
                if let u = URL(string: code.verificationUri) { openURL(u) }
            } label: { Label("Copy code and open GitHub", systemImage: "safari") }
                .buttonStyle(AccentButtonStyle())
            Button {
                UIPasteboard.general.string = code.userCode
                copied = true
            } label: { Label(copied ? "Copied" : "Copy code", systemImage: copied ? "checkmark" : "doc.on.doc") }
                .buttonStyle(SecondaryButtonStyle())
            HStack(alignment: .top, spacing: 10) {
                ProgressView().controlSize(.small)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Come back after you approve. Rocket finishes by itself.").tkFont(14).foregroundStyle(t.secondary)
                    if !model.signInLine.isEmpty {
                        Text(model.signInLine).tkFont(13).foregroundStyle(model.signInTrouble ? Color.orange : t.tertiary)
                            .accessibilityIdentifier("signInLine")
                    }
                }
                Spacer(minLength: 0)
            }
            HStack {
                Button("I've approved it: check now") { model.checkSignInNow() }
                    .tkFont(15, weight: .semibold).foregroundStyle(t.text)
                    .accessibilityIdentifier("checkNow")
                Spacer()
                Button("Cancel") { model.cancelSignIn() }
                    .tkFont(15).foregroundStyle(t.secondary)
            }
            .buttonStyle(.plain)
            .frame(minHeight: 44)
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(t.surface))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(t.hairline, lineWidth: 0.5))
    }
}

/// "Use a token instead": paste a GitHub token, or switch to your own GitHub App.
struct TokenSheet: View {
    @Binding var showCustomId: Bool
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss
    @State private var pastedToken = ""

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        let token = pastedToken.trimmingCharacters(in: .whitespacesAndNewlines)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("If you'd rather not use the GitHub App yet, paste a GitHub token. It stays on this iPhone, and it's never given to your build computer if it can administer repositories.")
                        .tkFont(15).foregroundStyle(t.secondary).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 8) {
                        SecureField("ghp_… or github_pat_…", text: $pastedToken)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                        Button {
                            pastedToken = (UIPasteboard.general.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                        } label: { Label("Paste", systemImage: "doc.on.clipboard") }
                            .buttonStyle(PillButtonStyle())
                    }
                    .padding(.leading, 14).padding(.trailing, 6).frame(minHeight: 52)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(t.text.opacity(t.dark ? 0.07 : 0.045)))
                    Button {
                        Task { await model.signedIn(with: GitHubToken(accessToken: token, kind: "pat")) }
                        dismiss()
                    } label: { Text("Use this token") }
                        .buttonStyle(AccentButtonStyle(enabled: token.count >= 20 && !model.busy))
                        .disabled(token.count < 20 || model.busy)
                    if model.githubClientId == AppModel.builtInClientId && !showCustomId {
                        Button { showCustomId = true; dismiss() } label: {
                            Text("Use my own GitHub App instead").tkFont(15, weight: .medium).foregroundStyle(t.secondary)
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 20)
            }
            .scrollIndicators(.hidden)
            .pageHeader("Use a token", leading: .close, inline: true)
            .tkPage()
        }
        .presentationDetents([.medium, .large])
    }
}

/// The welcome picture: three app screens fanned out, each in its own colour, with its name where it can be seen.
struct WelcomeFan: View {
    var body: some View {
        ZStack {
            AppMock(name: "Pantry Pal", icon: "cart.fill", hex: "#D9532B", width: 132, trailing: false)
                .rotationEffect(.degrees(-9)).offset(x: -116, y: 26)
            AppMock(name: "Split It", icon: "dollarsign", hex: "#2457D6", width: 132, trailing: true)
                .rotationEffect(.degrees(9)).offset(x: 116, y: 26)
            AppMock(name: "Trail Notes", icon: "map.fill", hex: "#2F6B4F", width: 170, trailing: false)
        }
        .frame(maxWidth: .infinity).frame(height: 340)
        .accessibilityHidden(true)
    }
}

/// One app screen in the welcome picture: an icon, the app's name and a few list rows.
/// The side screens line their content up on their outer edge, so the middle screen never covers a name.
private struct AppMock: View {
    var name: String
    var icon: String
    var hex: String
    var width: CGFloat
    var trailing: Bool
    private static let bars: [CGFloat] = [0.46, 0.34, 0.42, 0.28]

    var body: some View {
        let color = Color(RGB(hex: hex)!)
        let align: HorizontalAlignment = trailing ? .trailing : .leading
        let edge: Alignment = trailing ? .trailing : .leading
        VStack(alignment: align, spacing: width * 0.07) {
            Image(systemName: icon)
                .font(.system(size: width * 0.13, weight: .bold))
                .foregroundStyle(color)
                .frame(width: width * 0.26, height: width * 0.26)
                .background(Circle().fill(Color.white))
            Text(name)
                .font(.system(size: width * 0.115, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(1).minimumScaleFactor(0.7)
            VStack(spacing: width * 0.045) {
                ForEach(0..<4, id: \.self) { i in
                    HStack(spacing: width * 0.05) {
                        Circle().fill(Color.white.opacity(0.55)).frame(width: width * 0.07, height: width * 0.07)
                        Capsule().fill(Color.white.opacity(0.38)).frame(width: width * Self.bars[i], height: width * 0.05)
                    }
                    .padding(.horizontal, width * 0.06)
                    .frame(maxWidth: .infinity, minHeight: width * 0.17, alignment: edge)
                    .background(RoundedRectangle(cornerRadius: width * 0.06, style: .continuous).fill(Color.white.opacity(0.14)))
                }
            }
            .padding(.top, width * 0.02)
            Spacer(minLength: 0)
        }
        .padding(width * 0.1)
        .frame(width: width, height: width * 1.9, alignment: trailing ? .topTrailing : .topLeading)
        .background(RoundedRectangle(cornerRadius: width * 0.17, style: .continuous).fill(color))
        .overlay(RoundedRectangle(cornerRadius: width * 0.17, style: .continuous).strokeBorder(Color.white.opacity(0.14), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.35), radius: 22, y: 12)
    }
}

/// Tap-by-tap steps to register Rocket's GitHub App (rule 50).
struct GitHubAppSetupSheet: View {
    @Environment(Appearance.self) private var appearance
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    private let steps: [String] = [
        "Tap “Open GitHub” below. It opens the page for a new GitHub App (sign in if asked).",
        "GitHub App name: type “rocket-” and anything after it, for example rocket-brett.",
        "Homepage URL: type https://github.com/2c2bhdhw9z-cell/Rocket",
        "Leave Callback URL empty. Make sure “Expire user authorization tokens” is ticked (8-hour sign-ins).",
        "Tick “Enable Device Flow”.",
        "Under Webhook, untick “Active”.",
        "Repository permissions: Contents → Read and write. Pages → Read-only. Actions → Read-only. Leave Administration at No access.",
        "Still under permissions, set “Repository creation” to Read and write. This is what lets Rocket make your private rocket-data and project repos (without it GitHub says “Resource not accessible by integration”).",
        "Where can this GitHub App be installed? Choose “Only on this account”.",
        "Tap “Create GitHub App”. Copy the Client ID near the top (it starts with Iv). Not the App ID (a number) and not a fingerprint (starts with SHA256:).",
        "You don't need a private key or a client secret: skip “Generate a private key” and “Generate a new client secret”. Rocket signs in with device flow only.",
        "Tap “Install App” on the left, choose your account, pick “Only select repositories”, choose any repo for now, and tap Install. Rocket adds its own repos to this list as it makes them.",
        "Come back and paste the Client ID into Rocket, then tap Sign in with GitHub.",
    ]

    private let fixSteps: [String] = [
        "Open Developer settings → GitHub Apps → your Rocket app → Permissions & events.",
        "Set “Repository creation” to Read and write. Keep Administration at No access. Tap Save changes.",
        "Open Settings → Applications → Installed GitHub Apps → your Rocket app → Configure, tap “Review request” and accept the new permission.",
        "Back in Rocket, sign in again, so the new sign-in carries the permission.",
    ]

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(Array(steps.enumerated()), id: \.offset) { i, s in
                        HStack(alignment: .top, spacing: 12) {
                            Text("\(i + 1)").font(.subheadline.bold()).foregroundStyle(appearance.onAccent).frame(width: 26, height: 26)
                                .background(appearance.accentGradient, in: Circle())
                            Text(s).font(.subheadline)
                        }
                        .padding(.vertical, 4)
                    }
                } footer: {
                    Text("The client ID isn't secret. Rocket never asks for a client secret.")
                }
                Section {
                    Button("Open GitHub") { openURL(URL(string: "https://github.com/settings/apps/new")!) }
                        .fontWeight(.semibold)
                }
                Section {
                    ForEach(Array(fixSteps.enumerated()), id: \.offset) { i, s in
                        HStack(alignment: .top, spacing: 12) {
                            Text("\(i + 1)").font(.subheadline.bold()).foregroundStyle(appearance.onAccent).frame(width: 26, height: 26)
                                .background(appearance.accentGradient, in: Circle())
                            Text(s).font(.subheadline)
                        }
                        .padding(.vertical, 4)
                    }
                    Button("Open my GitHub Apps") { openURL(URL(string: "https://github.com/settings/apps")!) }
                } header: {
                    Text("Already made the app? Fix “couldn't create”")
                }
            }
            .navigationTitle("Set up the GitHub App")
            .tkOpaqueSheet()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

/// GitHub knows who you are, but Rocket couldn't open your apps: GitHub didn't answer, or the storage isn't where it was.
/// Says why and what you can do. Nothing on this iPhone is erased, and nothing new is made unless you ask for it.
struct SignedInProblemView: View {
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.openURL) private var openURL
    @State private var confirmEmpty = false

    var body: some View {
        let missing = model.storageMissing
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 14) {
                        Image(systemName: missing == nil ? "exclamationmark.triangle.fill" : "externaldrive.fill.badge.questionmark")
                            .font(.system(size: 28, weight: .semibold)).foregroundStyle(.orange)
                            .frame(width: 64, height: 64)
                            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.orange.opacity(0.14)))
                        Text(missing == nil ? "Rocket couldn't open your apps" : missing?.elsewhere == nil ? "Your storage isn't there" : "Your storage has moved")
                            .tkFont(34, weight: .bold).fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("problemTitle")
                        Text("Nothing on this iPhone is erased.")
                            .tkFont(17).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.top, 24)

                    if let p = model.signedInProblem {
                        VStack(alignment: .leading, spacing: 8) {
                            Label(p.message, systemImage: "exclamationmark.triangle.fill")
                                .font(.subheadline.weight(.semibold)).foregroundStyle(.orange)
                            if !p.detail.isEmpty, !p.message.contains(p.detail) {
                                Text(SecretScrubber.scrub(String(p.detail.prefix(300)))).font(.footnote).foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .card()
                        .accessibilityIdentifier("signedInProblem")
                    }

                    VStack(spacing: 10) {
                        if let owner = missing?.elsewhere {
                            Button { Task { await model.useStorage(in: owner) } } label: { working(Text("Use the one in \(owner)")) }
                                .buttonStyle(AccentButtonStyle(enabled: !model.busy))
                                .accessibilityIdentifier("useStorage")
                            Button { Task { await model.afterSignIn() } } label: { Label("Try again", systemImage: "arrow.clockwise") }
                                .buttonStyle(SecondaryButtonStyle())
                                .accessibilityIdentifier("tryAgain")
                        } else {
                            Button { Task { await model.afterSignIn() } } label: { working(Label("Try again", systemImage: "arrow.clockwise")) }
                                .buttonStyle(AccentButtonStyle(enabled: !model.busy))
                                .accessibilityIdentifier("tryAgain")
                        }
                        if missing != nil {
                            Button { openURL(model.giveAccessURL) } label: { Label("Give Rocket access on GitHub", systemImage: "arrow.up.right") }
                                .buttonStyle(SecondaryButtonStyle())
                                .accessibilityIdentifier("giveAccess")
                        }
                    }
                    .disabled(model.busy)

                    VStack(spacing: 0) {
                        if let missing {
                            Button { confirmEmpty = true } label: {
                                Text(missing.hasOther ? "Use the one in \(missing.login) instead" : "Start with an empty one")
                                    .tkFont(15, weight: .medium).foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity, minHeight: 44)
                            }
                            .accessibilityIdentifier("startEmpty")
                        }
                        Button { model.signInAgain() } label: {
                            Text("Sign in with a different account").tkFont(15, weight: .medium).foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .accessibilityIdentifier("differentAccount")
                    }
                    .buttonStyle(.plain)
                    .disabled(model.busy)
                }
                .padding(20)
            }
            .scrollIndicators(.hidden)
            .tkPage()
            .toolbar(.hidden, for: .navigationBar)
            .confirmationDialog(missing?.hasOther == true ? "Use the storage in \(missing?.login ?? "this account")?" : "Start with an empty storage?",
                                isPresented: $confirmEmpty, titleVisibility: .visible) {
                Button(missing?.hasOther == true ? "Use it" : "Start empty") { Task { await model.startWithEmptyStorage() } }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Your earlier apps won't show in Rocket. They aren't deleted: they stay wherever your old storage is on GitHub.")
            }
        }
    }

    @ViewBuilder private func working(_ label: some View) -> some View {
        if model.busy { ProgressView() } else { label }
    }
}
