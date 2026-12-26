import SwiftUI
import RocketCore

/// Sign in with GitHub (GitHub App device flow): the first time, and again when a sign-in has ended.
struct SignInView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @State private var showSetup = false
    @State private var showToken = false
    @State private var copied = false
    @FocusState private var idFocused: Bool
    @State private var showCustomId = false

    var body: some View {
        let again = model.canPutOffSignIn
        FullPage(title: model.deviceCode != nil ? "Enter this code on GitHub" : again ? "Sign in again" : "Say it. Rocket builds it.",
                 text: model.deviceCode != nil ? "Come back after you approve. Rocket finishes by itself." : again ? "Your chats and apps are still here." : "Your apps are kept in your own GitHub.") {
            RocketBadge()
        } extra: {
            VStack(spacing: 18) {
                if let code = model.deviceCode { self.code(code) }
                else if model.githubClientId != AppModel.builtInClientId || showCustomId { clientId }
                // "Sign in again" already says the sign-in has ended.
                if !model.signInProblem.isEmpty, !(again && model.signInProblem == FriendlyError.signInEnded().message) {
                    Text(model.signInProblem).tkFont(15).foregroundStyle(Color.need).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("signInProblem")
                }
                if model.busy { BusyLine("Opening your apps…") }
                else if model.finishingSignIn { BusyLine("Signed in. Finishing up…") }
            }
        } actions: {
            if let code = model.deviceCode {
                Button("Copy code and open GitHub") {
                    copy(code)
                    if let u = URL(string: code.verificationUri) { openURL(u) }
                }
                .buttonStyle(AccentButtonStyle())
                Button("I've approved it") { model.checkSignInNow() }.buttonStyle(SecondaryButtonStyle()).accessibilityIdentifier("checkNow")
                Button("Cancel") { model.cancelSignIn() }.buttonStyle(TextButtonStyle())
            } else {
                Button { Task { await model.beginSignIn() } } label: {
                    HStack(spacing: 10) {
                        Image("logo-github").renderingMode(.template).resizable().scaledToFit().frame(width: 20, height: 20)
                        Text("Continue with GitHub")
                    }
                }
                .buttonStyle(AccentButtonStyle())
                .disabled(!idValid || model.busy)
                if again {
                    Button("Not now") { model.putOffSignIn() }.buttonStyle(TextButtonStyle()).accessibilityIdentifier("notNow")
                }
                if !again || model.token?.isGitHubApp == false {
                    Button("Use a token instead") { showToken = true }.buttonStyle(TextButtonStyle())
                }
            }
        }
        .sheet(isPresented: $showSetup) { GitHubAppSetupSheet() }
        .sheet(isPresented: $showToken) { TokenSheet(showCustomId: $showCustomId) }
    }

    private var idValid: Bool {
        if case .success = GitHubClientID.validate(model.githubClientId) { return true }
        return false
    }

    private func copy(_ code: DeviceCode) {
        UIPasteboard.general.string = code.userCode
        withAnimation(.snappy) { copied = true }
    }

    /// GitHub's one-time code. Tap it to copy it.
    private func code(_ code: DeviceCode) -> some View {
        VStack(spacing: 12) {
            Button { copy(code) } label: {
                VStack(spacing: 6) {
                    Text(code.userCode).font(.system(size: 38, weight: .semibold, design: .monospaced)).kerning(3)
                        .foregroundStyle(Color.ink).minimumScaleFactor(0.6).lineLimit(1)
                    Text(copied ? "Copied" : "Tap to copy").tkFont(14).foregroundStyle(Color.soft).contentTransition(.opacity)
                }
                .padding(.vertical, 20).padding(.horizontal, 16).frame(maxWidth: .infinity)
                .cardSurface()
            }
            .buttonStyle(Press(scale: 0.98))
            .accessibilityLabel("Code \(code.userCode). Tap to copy")
            if !model.signInLine.isEmpty {
                Text(model.signInLine).tkFont(14).foregroundStyle(model.signInTrouble ? Color.need : Color.faint)
                    .accessibilityIdentifier("signInLine")
            }
        }
    }

    /// Only when you use your own GitHub App: its Client ID, with the tap-by-tap help.
    private var clientId: some View {
        @Bindable var model = model
        return VStack(alignment: .leading, spacing: 10) {
            TextField("Your GitHub App's Client ID", text: $model.githubClientId)
                .tkFont(17, design: .monospaced).textInputAutocapitalization(.never).autocorrectionDisabled()
                .focused($idFocused).fieldWell(focused: idFocused)
                .accessibilityIdentifier("clientId")
            if case .failure(let e) = GitHubClientID.validate(model.githubClientId), !model.githubClientId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                QuietNote(text: e.message).multilineTextAlignment(.leading)
            }
            Button("How do I get this?") { showSetup = true }.buttonStyle(TextButtonStyle())
        }
    }
}

/// "Use a token instead": paste a GitHub token, or switch to your own GitHub App.
struct TokenSheet: View {
    @Binding var showCustomId: Bool
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var pastedToken = ""
    @FocusState private var focused: Bool

    var body: some View {
        let token = pastedToken.trimmingCharacters(in: .whitespacesAndNewlines)
        RKForm {
            HStack(spacing: 8) {
                SecureField("ghp_… or github_pat_…", text: $pastedToken).tkFont(17)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().focused($focused)
                Button("Paste") { pastedToken = (UIPasteboard.general.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }.buttonStyle(PillButtonStyle())
            }
            .fieldWell(focused: focused)
            RKFootnote("It stays on this iPhone. Your build computer never gets it if it can manage repositories.")
            Button("Use this token") {
                Task { await model.signedIn(with: GitHubToken(accessToken: token, kind: "pat")) }
                dismiss()
            }
            .buttonStyle(AccentButtonStyle())
            .disabled(token.count < 20 || model.busy)
            if model.githubClientId == AppModel.builtInClientId && !showCustomId {
                Button("Use my own GitHub App instead") { showCustomId = true; dismiss() }.buttonStyle(TextButtonStyle())
            }
        }
        .pageHeader("Use a token")
        .tkSheet()
        .fitSheet()
    }
}

/// Tap-by-tap steps to register your own GitHub App.
struct GitHubAppSetupSheet: View {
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
        RKForm {
            NumberedSteps(steps: steps).card()
            Button("Open GitHub") { openURL(URL(string: "https://github.com/settings/apps/new")!) }.buttonStyle(AccentButtonStyle())
            RKFootnote("The client ID isn't secret. Rocket never asks for a client secret.")
            TKCaps("Already made it? Fix “couldn't create”")
            NumberedSteps(steps: fixSteps).card()
            Button("Open my GitHub Apps") { openURL(URL(string: "https://github.com/settings/apps")!) }.buttonStyle(SecondaryButtonStyle())
        }
        .pageHeader("Set up the GitHub App")
        .tkSheet()
    }
}

/// GitHub knows who you are, but Rocket couldn't open your apps: GitHub didn't answer, or the storage isn't where it was.
/// Says why and what you can do. Nothing on this iPhone is erased, and nothing new is made unless you ask for it.
struct SignedInProblemView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var confirmEmpty = false

    var body: some View {
        ZStack {
            if confirmEmpty, let missing = model.storageMissing { startEmpty(missing).transition(.opacity) } else { problem.transition(.opacity) }
        }
    }

    private var problem: some View {
        let missing = model.storageMissing
        let title: String, text: String
        if let missing {
            if let owner = missing.elsewhere {
                title = "Rocket's storage is now in \(owner)"
                text = "Your apps and chats moved with it. Use it from here on?"
            } else {
                title = "Rocket can't find your storage"
                text = "It may have moved to an account Rocket isn't allowed to see. Nothing has been replaced."
            }
        } else {
            title = "Rocket couldn't open your apps"
            text = "Nothing on this iPhone is erased."
        }
        return FullPage(title: title, text: text, titleID: "problemTitle") {
            BadgeIcon(ic: missing == nil ? "offline" : "storage", needsYou: true)
        } extra: {
            // Storage that moved is already explained above.
            if missing == nil, let p = model.signedInProblem {
                VStack(spacing: 6) {
                    Text(p.message).tkFont(15).foregroundStyle(Color.need)
                    if !p.detail.isEmpty, !p.message.contains(p.detail) {
                        Text(SecretScrubber.scrub(String(p.detail.prefix(300)))).tkFont(14).foregroundStyle(Color.faint)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 320)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("signedInProblem")
            }
        } actions: {
            if let owner = missing?.elsewhere {
                Button { Task { await model.useStorage(in: owner) } } label: { working("Use this storage") }.buttonStyle(AccentButtonStyle()).accessibilityIdentifier("useStorage")
                again(SecondaryButtonStyle(), main: false)
            } else if missing != nil {
                Button("Give Rocket access") { openURL(model.giveAccessURL) }.buttonStyle(AccentButtonStyle()).accessibilityIdentifier("giveAccess")
                again(SecondaryButtonStyle(), main: true)
            } else {
                again(AccentButtonStyle(), main: true)
            }
            VStack(spacing: 0) {
                if let missing {
                    Button(missing.hasOther ? "Use the one in \(missing.login) instead" : "Start with an empty one") { show(true) }
                        .buttonStyle(TextButtonStyle()).accessibilityIdentifier("startEmpty")
                }
                Button("Sign in with a different account") { model.signInAgain() }.buttonStyle(TextButtonStyle()).accessibilityIdentifier("differentAccount")
            }
            .disabled(model.busy)
        }
        .disabled(model.busy)
    }

    /// Nothing gets replaced without this second question.
    private func startEmpty(_ missing: RocketDataRepo.NotFound) -> some View {
        FullPage(title: missing.hasOther ? "Use the storage in \(missing.login)?" : "Start with nothing in it?",
                 text: "Your old apps and chats won't show in Rocket. They aren't deleted.") {
            BadgeIcon(ic: "storage", needsYou: true)
        } extra: {
            EmptyView()
        } actions: {
            Button("Go back") { show(false) }.buttonStyle(AccentButtonStyle())
            Button(missing.hasOther ? "Use it" : "Start empty") { show(false); Task { await model.startWithEmptyStorage() } }
                .buttonStyle(SecondaryButtonStyle(tint: .bad))
        }
    }

    private func show(_ on: Bool) { withAnimation(calm ? nil : .smooth(duration: 0.3)) { confirmEmpty = on } }

    private func again<S: ButtonStyle>(_ style: S, main: Bool) -> some View {
        Button { Task { await model.afterSignIn() } } label: { if main { working("Try again") } else { Text("Try again") } }
            .buttonStyle(style).accessibilityIdentifier("tryAgain")
    }

    @ViewBuilder private func working(_ title: String) -> some View {
        if model.busy { ProgressView() } else { Text(title) }
    }
}
