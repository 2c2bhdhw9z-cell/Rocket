import SwiftUI
import RocketCore

/// A new app: the ship above the Earth, one question, and the message box.
struct NewAppScreen: View {
    var opened: (Project) -> Void
    var bringIn: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.verticalSizeClass) private var height
    @Environment(\.colorScheme) private var scheme
    @State private var prompt = ""
    @State private var attachments: [Attachment] = []
    @State private var creating = false
    @State private var typing = false

    var body: some View {
        GeometryReader { g in
            VStack(spacing: 0) {
                if height != .compact {
                    Image("Ship").resizable().scaledToFit()
                        .frame(height: typing ? 84 : min(170, g.size.height * 0.25))
                        .rotationEffect(.degrees(16))
                        .accessibilityHidden(true)
                }
                Text("What are we building?").tkFont(26, weight: .semibold).kerning(-0.4).foregroundStyle(Color.ink)
                    .padding(.top, 18).accessibilityAddTraits(.isHeader)
                Text("Say it in your own words. You can change anything later.")
                    .tkFont(17).foregroundStyle(Color.soft).padding(.top, 6).frame(maxWidth: 280)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .offset(y: typing ? 0 : -g.size.height * 0.03)
        }
        .animation(.smooth(duration: 0.35), value: typing)
        .background { earth }
        .launchBody()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 10) {
                if model.signInEnded { SignInEndedCard() }
                else {
                    if let w = model.quietWarning {
                        Button { model.fuelOpen = true } label: { QuietNote(text: w, ic: "fuel") }.buttonStyle(.plain).padding(.horizontal, 12)
                    }
                    CertificateNote().padding(.horizontal, 12)
                    Composer(draft: $prompt, attachments: $attachments, placeholder: "Describe an app", canSend: !creating,
                             working: creating, bringIn: bringIn, typing: $typing) { Task { await make() } }
                }
            }
            .padding(.horizontal, 14).padding(.bottom, 8)
            .launchBar(from: .bottom)
        }
    }

    /// The Earth from the end of the launch, along the bottom of the screen.
    private var earth: some View {
        GeometryReader { g in
            Image("Earth").resizable().scaledToFill()
                .frame(width: g.size.width, height: g.size.height, alignment: .bottom)
                .clipped()
                .opacity(scheme == .dark ? 0.9 : 0)
                .mask { LinearGradient(stops: [.init(color: .clear, location: 0.03), .init(color: .black, location: 0.26)], startPoint: .top, endPoint: .bottom) }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    /// The app is made at once and the request goes to the build computer.
    private func make() async {
        let text = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        creating = true
        defer { creating = false }
        let photos = attachments.photos, files = attachments.files
        // "Plan first" switched on here carries over to the new app's chat.
        let plan = model.planMode[AppModel.newAppKey] == true
        if let p = await model.startApp(from: text, files: files.map(\.name)) {
            prompt = ""
            attachments = []
            if plan { model.setPlanMode(true, for: p.slug); model.setPlanMode(false, for: AppModel.newAppKey) }
            opened(p)
            if !model.demo { Task { await model.sendChat(text, slug: p.slug, milestoneId: nil, images: photos, files: files, planOnly: plan) } }
        }
    }
}

/// Where the message box would be when GitHub no longer accepts the sign-in: nothing can be sent or saved until then.
struct SignInEndedCard: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Your GitHub sign-in ended").tkFont(17, weight: .semibold).foregroundStyle(Color.ink)
            Text("Your chats and apps are still here.").tkFont(15).foregroundStyle(Color.soft)
            Button("Sign in again") { model.signInAgain() }
                .buttonStyle(AccentButtonStyle())
                .padding(.top, 12)
                .accessibilityIdentifier("signInAgain")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.sheetCard))
    }
}

/// The signing certificate ends soon (read from Rocket's own profile): one quiet line 30, 7 and 1 day ahead.
/// Hiding it hides it until the next step.
struct CertificateNote: View {
    @State private var days: Int? = LaunchOptions.screen == "home-cert-expiring" ? 6 : SigningProfile.load()?.daysLeft()
    @AppStorage("certWarnDismissedStep") private var dismissedStep = 0

    var body: some View {
        if let days, let text = CertificateWarning.message(daysLeft: days), dismissedStep != CertificateWarning.step(daysLeft: days) {
            HStack(alignment: .top, spacing: 0) {
                QuietNote(text: text)
                Button { dismissedStep = CertificateWarning.step(daysLeft: days) } label: {
                    Image(ic: "close").icon(16).foregroundStyle(Color.faint).frame(width: 44, height: 28).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel("Hide")
            }
            .accessibilityIdentifier("certificateBanner")
        }
    }
}
