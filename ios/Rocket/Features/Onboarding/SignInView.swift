import SwiftUI
import RocketCore

/// First launch, step 1: sign in with GitHub (GitHub App device flow, rule 42/50).
struct SignInView: View {
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.openURL) private var openURL

    @State private var showSetup = false
    @State private var showToken = false
    @State private var pastedToken = ""
    @State private var copied = false

    @FocusState private var idFocused: Bool
    @State private var showCustomId = false

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            WithTK { t in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if model.deviceCode == nil { WelcomeFan().padding(.top, 20).padding(.bottom, 8) }
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Rocket").tkFont(17, weight: .bold)
                        Text("Say the app.\nGet the app.").font(.system(size: 42, weight: .heavy)).kerning(-1)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        Text("Describe it in a chat. Rocket builds it and keeps it in your own GitHub.")
                            .tkFont(17).foregroundStyle(t.secondary).fixedSize(horizontal: false, vertical: true)
                    }

                    if let code = model.deviceCode {
                        codeCard(code)
                    } else {
                        if model.githubClientId != AppModel.builtInClientId || showCustomId {
                            VStack(alignment: .leading, spacing: 12) {
                                Label("GitHub App Client ID", systemImage: "key.horizontal.fill")
                                    .font(.subheadline.weight(.semibold))
                                TextField("Iv23li…", text: $model.githubClientId)
                                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                                    .font(.body.monospaced())
                                    .focused($idFocused)
                                    .fieldWell(focused: idFocused)
                                    .accessibilityIdentifier("clientId")
                                if case .failure(let e) = GitHubClientID.validate(model.githubClientId), !model.githubClientId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                    Label(e.message, systemImage: "exclamationmark.triangle.fill")
                                        .font(.footnote).foregroundStyle(.orange)
                                }
                                Button { showSetup = true } label: {
                                    Label("How do I get this? 2 minutes, tap by tap", systemImage: "questionmark.circle.fill")
                                }
                                .font(.footnote.weight(.semibold)).foregroundStyle(appearance.accentText)
                                .frame(minHeight: 44)
                            }
                            .card()
                        }

                        Button {
                            Task { await model.beginSignIn() }
                        } label: {
                            Label {
                                Text("Continue with GitHub")
                            } icon: {
                                Image(systemName: "person.badge.key.fill")
                            }
                            .tkFont(17, weight: .semibold)
                            .foregroundStyle(t.dark ? Color.black : Color.white)
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .background(Capsule().fill(t.text.opacity(idValid ? 1 : 0.3)))
                        }
                        .buttonStyle(.plain)
                        .disabled(!idValid || model.busy)
                        .padding(.top, 6)
                    }

                    if !model.signInProblem.isEmpty {
                        Label(model.signInProblem, systemImage: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(.orange)
                            .accessibilityIdentifier("signInProblem")
                    }
                    if model.finishingSignIn && !model.busy {
                        HStack(spacing: 10) { ProgressView(); Text("Signed in. Finishing up…").font(.subheadline) }
                            .card(padding: 14)
                    }

                    if model.busy {
                        HStack(spacing: 10) { ProgressView(); Text("Setting up your private rocket-data…").font(.subheadline) }
                            .card(padding: 14)
                    }

                    if model.deviceCode == nil {
                        Button { withAnimation(.snappy) { showToken.toggle() } } label: {
                            Text("Use a token instead").tkFont(16, weight: .semibold).foregroundStyle(t.secondary)
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.plain)
                    }
                    if showToken {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("If you'd rather not set up the GitHub App yet, paste a GitHub token. It stays on this iPhone and is never given to your build computer if it can administer repositories.")
                                .font(.footnote).foregroundStyle(.secondary)
                            SecureField("ghp_… or github_pat_…", text: $pastedToken)
                                .textInputAutocapitalization(.never).autocorrectionDisabled()
                                .fieldWell()
                            HStack {
                                Button("Paste") { pastedToken = (UIPasteboard.general.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
                                    .buttonStyle(PillButtonStyle())
                                Spacer()
                                Button("Use this token") {
                                    let t = pastedToken.trimmingCharacters(in: .whitespacesAndNewlines)
                                    Task { await model.signedIn(with: GitHubToken(accessToken: t, kind: "pat")) }
                                }
                                .buttonStyle(PillButtonStyle(prominent: true))
                                .disabled(pastedToken.trimmingCharacters(in: .whitespacesAndNewlines).count < 20 || model.busy)
                            }
                            if model.githubClientId == AppModel.builtInClientId && !showCustomId {
                                Button("Use my own GitHub App instead") { showCustomId = true }
                                    .font(.footnote.weight(.semibold)).foregroundStyle(appearance.accentText)
                                    .frame(minHeight: 44)
                            }
                        }
                        .card()
                        .transition(.opacity)
                    }
                }
                .padding(.horizontal, 22).padding(.bottom, 20)
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollIndicators(.hidden)
            .tkPage()
            }
            .sheet(isPresented: $showSetup) { GitHubAppSetupSheet() }
        }
    }

    private var idValid: Bool {
        if case .success = GitHubClientID.validate(model.githubClientId) { return true }
        return false
    }

    private func codeCard(_ code: DeviceCode) -> some View {
        VStack(spacing: 16) {
            Label("Enter this code on GitHub", systemImage: "number.square.fill").font(.headline)
            Text(code.userCode)
                .font(.system(size: 40, weight: .bold, design: .monospaced))
                .kerning(4)
                .textSelection(.enabled)
                .padding(.vertical, 12).padding(.horizontal, 18)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(appearance.accentColor.opacity(0.12)))
            HStack(spacing: 12) {
                Button {
                    UIPasteboard.general.string = code.userCode
                    copied = true
                } label: { Label(copied ? "Copied" : "Copy code", systemImage: copied ? "checkmark" : "doc.on.doc") }
                    .buttonStyle(SecondaryButtonStyle())
                Button {
                    UIPasteboard.general.string = code.userCode
                    if let u = URL(string: code.verificationUri) { openURL(u) }
                } label: { Label("Open GitHub", systemImage: "safari.fill") }
                    .buttonStyle(AccentButtonStyle())
            }
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Come back after you approve. Rocket finishes by itself.").font(.footnote).foregroundStyle(.secondary)
            }
            Text(model.signInLine).font(.caption).foregroundStyle(model.signInTrouble ? .orange : .secondary)
                .accessibilityIdentifier("signInLine")
            Button("I've approved it: check now") { model.checkSignInNow() }
                .buttonStyle(SecondaryButtonStyle())
                .accessibilityIdentifier("checkNow")
            Button("Cancel") { model.cancelSignIn() }
                .font(.subheadline).frame(minHeight: 44)
        }
        .frame(maxWidth: .infinity)
        .card(padding: 22)
    }
}

/// The Welcome picture: three app cards fanned out, each in its own colour with its name.
struct WelcomeFan: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            card("Pantry Pal", "#D9532B", width: 130).rotationEffect(.degrees(-8)).offset(x: -128, y: 30)
            card("Split It", "#2457D6", width: 130).rotationEffect(.degrees(8)).offset(x: 128, y: 30)
            card("Trail Notes", "#2F6B4F", width: 168)
        }
        .frame(maxWidth: .infinity).frame(height: 330)
        .accessibilityHidden(true)
    }

    private func card(_ name: String, _ hex: String, width: CGFloat) -> some View {
        ZStack(alignment: .bottomLeading) {
            RoundedRectangle(cornerRadius: width * 0.16, style: .continuous).fill(Color(RGB(hex: hex)!))
            Text(name).font(.system(size: width * 0.12, weight: .bold)).foregroundStyle(.white).padding(width * 0.1)
        }
        .frame(width: width, height: width * 1.9)
        .shadow(color: .black.opacity(scheme == .dark ? 0 : 0.16), radius: 18, y: 10)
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
        "Back in Rocket, sign out and sign in again, so the new sign-in carries the permission.",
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

/// Signed in to GitHub, but setting up didn't finish. Says why, with Try again; the sign-in is kept.
struct SignedInProblemView: View {
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 14) {
                        IconTile(systemName: "checkmark.seal.fill", size: 64, tint: .green)
                        Text("You're signed in").font(.system(.largeTitle, design: .rounded, weight: .bold))
                        Text("Rocket couldn't finish setting up. Your sign-in is kept, so you don't need to sign in again.")
                            .font(.body).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.top, 24)

                    if let p = model.signedInProblem {
                        VStack(alignment: .leading, spacing: 8) {
                            Label(p.message, systemImage: "exclamationmark.triangle.fill")
                                .font(.subheadline.weight(.semibold)).foregroundStyle(.orange)
                            if !p.detail.isEmpty, !p.message.contains(p.detail) {
                                Text(SecretScrubber.scrub(String(p.detail.prefix(300)))).font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .card()
                        .accessibilityIdentifier("signedInProblem")
                    }

                    Button {
                        Task { await model.afterSignIn() }
                    } label: {
                        if model.busy { ProgressView() } else { Label("Try again", systemImage: "arrow.clockwise") }
                    }
                    .buttonStyle(AccentButtonStyle(enabled: !model.busy))
                    .disabled(model.busy)
                    .accessibilityIdentifier("tryAgain")

                    Button("Sign in with a different account", role: .destructive) { model.signOut() }
                        .font(.subheadline).frame(maxWidth: .infinity, minHeight: 44)
                }
                .padding(20)
            }
            .background(GlowBackground())
        }
    }
}
