import SwiftUI
import UniformTypeIdentifiers
import RocketCore

/// Home: the place to start a new app. Rocket's mark and one question in the middle, a way back into the app
/// you last worked on, ideas to start from, and the chat box at the bottom (like the reference apps' home).
struct HomeView: View {
    @Binding var path: NavigationPath
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme
    @State private var importing = ["home-import", "home-import-github"].contains(LaunchOptions.screen ?? "")
    @State private var prompt = ""
    @State private var attachments: [Attachment] = []
    @State private var creating = false

    /// Ready-made starts: tap one and its full request goes into the chat box, to send or change.
    private struct Idea { let icon: String; let title: String; let prompt: String }
    private static let ideas: [Idea] = [
        Idea(icon: "checklist", title: "A to-do list", prompt: "Make a to-do list app where I can add tasks, tick them off and delete them. Keep my tasks when I close it."),
        Idea(icon: "gamecontroller", title: "A simple game", prompt: "Make a simple tap game with a score, a 30-second timer and a best score that's kept."),
        Idea(icon: "trophy", title: "A club scoreboard", prompt: "Make an app for my club to keep match scores and player stats."),
        Idea(icon: "fork.knife", title: "A recipe book", prompt: "Make a recipe book where I can save recipes with a photo, the ingredients and the steps."),
        Idea(icon: "dollarsign.circle", title: "Split the bill", prompt: "Make an app that splits a bill between friends, with tip, and shows who owes what."),
    ]

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        let list = model.projects.visible
        let last = list.max { $0.updatedAt < $1.updatedAt }
        let building = list.first { model.buildComputer.isBuilding($0.slug) }
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                AvatarButton()
                Spacer(minLength: 0)
                FuelPill()
            }
            .padding(.horizontal, 16).padding(.top, 4)
            if let building {
                Button { path.append(building) } label: { BuildingPill(project: building) }
                    .buttonStyle(.plain)
                    .padding(.top, 10)
            }
            warnings.padding(.horizontal, 16)
            Spacer(minLength: 16)
            VStack(spacing: 16) {
                RocketMark(size: 56)
                    .padding(.bottom, 4)
                Text(greeting)
                    .tkFont(28, weight: .semibold)
                    .foregroundStyle(t.text)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if let last {
                    Button { path.append(last) } label: {
                        HStack(spacing: 8) {
                            AppThumb(project: last, size: 24)
                            (Text("Continue ").foregroundStyle(t.secondary) + Text(last.name).foregroundStyle(t.text))
                                .tkFont(15, weight: .medium)
                                .lineLimit(1)
                            Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(t.tertiary)
                        }
                        .padding(.leading, 7).padding(.trailing, 14)
                        .frame(height: 40)
                        .background(Capsule().fill(t.text.opacity(t.dark ? 0.1 : 0.07)))
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Continue \(last.name)")
                } else {
                    Button { importing = true } label: {
                        Label("Bring in a project", systemImage: "tray.and.arrow.down")
                            .tkFont(15, weight: .medium)
                            .foregroundStyle(t.text)
                            .padding(.horizontal, 16)
                            .frame(height: 40)
                            .background(Capsule().fill(t.text.opacity(t.dark ? 0.1 : 0.07)))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 32)
            Spacer(minLength: 16)
        }
        .frame(maxWidth: .infinity)
        .safeAreaBar(edge: .bottom) {
            VStack(spacing: 10) {
                if prompt.isEmpty && attachments.isEmpty {
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(Self.ideas, id: \.title) { idea in
                                Button { prompt = idea.prompt } label: {
                                    HStack(spacing: 7) {
                                        Image(systemName: idea.icon).font(.system(size: 14, weight: .semibold))
                                        Text(idea.title).tkFont(15, weight: .medium)
                                    }
                                    .foregroundStyle(t.text)
                                    .padding(.horizontal, 15).frame(height: 42)
                                    .contentShape(Capsule())
                                }
                                .buttonStyle(.plain)
                                .rocketGlass(Capsule())
                            }
                        }
                        .padding(.horizontal, 14)
                    }
                    .scrollIndicators(.hidden)
                    .scrollClipDisabled()
                    .transition(.opacity)
                }
                Composer(draft: $prompt, attachments: $attachments, placeholder: "Describe a new app", canSend: !creating) { Task { await make() } }
                    .overlay { if creating { ProgressView().controlSize(.large) } }
                    .padding(.horizontal, 14)
            }
            .padding(.bottom, 8)
            .animation(.snappy, value: prompt.isEmpty && attachments.isEmpty)
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $importing) {
            ImportSheet { p in importing = false; path.append(p) }
        }
        .onAppear(perform: openDemoScreen)
    }

    private var greeting: String {
        if let first = model.user?.name?.split(separator: " ").first, !first.isEmpty {
            return "What are we building, \(first)?"
        }
        return "What are we building?"
    }

    @ViewBuilder private var warnings: some View {
        VStack(spacing: 8) {
            if let warning = model.keyBalance?.warning() {
                warningRow(warning, "key.fill")
            }
            ForEach([model.e2bCredit.warning, model.spendGap].compactMap { $0 }, id: \.self) { w in
                warningRow(w, "exclamationmark.circle")
            }
            CertificateBanner()
        }
        .padding(.top, 10)
    }

    private func warningRow(_ text: String, _ icon: String) -> some View {
        Button { model.settingsOpen = true } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: icon).foregroundStyle(.orange)
                Text(text).tkFont(14).foregroundStyle(.primary)
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14).padding(.vertical, 11)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.orange.opacity(0.12)))
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    /// The project is made at once and the request goes to the build computer.
    private func make() async {
        let text = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        creating = true
        defer { creating = false }
        let photos = attachments.photos, files = attachments.files
        if let p = await model.createProject(name: HomeView.name(from: text), mode: .quick, firstMessage: model.demo ? text : nil) {
            prompt = ""
            attachments = []
            path.append(p)
            if !model.demo { Task { await model.sendChat(text, slug: p.slug, milestoneId: nil, images: photos, files: files) } }
        }
    }

    /// A short project name from the first words of the request; rename any time.
    static func name(from text: String) -> String {
        let stop: Set<String> = ["a", "an", "the", "make", "build", "create", "me", "app", "for", "my", "to", "that", "i", "want", "please"]
        let words = text.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        let keep = words.filter { !stop.contains($0.lowercased()) }.prefix(3)
        let name = (keep.isEmpty ? words.prefix(3) : keep).map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")
        return name.isEmpty ? "New app" : name
    }

    private func openDemoScreen() {
        guard model.demo, path.isEmpty, let s = LaunchOptions.screen, s.hasPrefix("workspace") || s.hasPrefix("roadmap"),
              let p = model.projects.visible.first else { return }
        path.append(p)
    }
}

/// "Club Scores is building · 62%" in glass, at the top of Home.
struct BuildingPill: View {
    var project: Project
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        let pct = buildPercent(project.slug, model)
        HStack(spacing: 9) {
            if let pct { ProgressRing(fraction: Double(pct) / 100, size: 20) } else { ProgressView().controlSize(.small) }
            (Text(project.name).fontWeight(.semibold).foregroundStyle(t.text) + Text(" is building").foregroundStyle(t.secondary))
                .lineLimit(1)
            if let pct { Text("\(pct)%").fontWeight(.semibold).monospacedDigit().foregroundStyle(t.text) }
        }
        .tkFont(14)
        .padding(.horizontal, 16).frame(height: 46)
        .rocketGlass(Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("buildingPill")
    }
}

/// A thin progress ring.
struct ProgressRing: View {
    var fraction: Double
    var size: CGFloat = 20
    var body: some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.2), lineWidth: size * 0.12)
            Circle().trim(from: 0, to: fraction).stroke(Color.primary, style: StrokeStyle(lineWidth: size * 0.12, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: size, height: size)
    }
}

/// Find an app by name, or bring one in.
struct ProjectSearchSheet: View {
    var projects: [Project]
    var open: (Project) -> Void
    var bringIn: () -> Void
    @State private var query = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(projects.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }) { p in
                    Button { open(p) } label: {
                        HStack(spacing: 12) {
                            AppThumb(project: p, size: 34)
                            Text(p.name).tkFont(16)
                            Spacer()
                            Text(shortAgo(p.updatedAt)).tkFont(13).foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                }
                Section { Button { bringIn() } label: { Label("Bring in a project", systemImage: "tray.and.arrow.down") } }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Your apps")
            .navigationTitle("Find an app")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

/// The Home fuel gauge: a flat arc with the percent left inside.
struct FuelHeader: View {
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance

    var body: some View {
        let fuel = model.prepaidFuel
        let tint: Color = (fuel.fraction ?? 1) <= 0.1 ? .orange : appearance.accentColor
        HStack(spacing: 12) {
            if let f = fuel.fraction {
                FuelArc(fraction: f, size: 56, lineWidth: 5, tint: tint, showsPercent: true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Fuel").tkFont(13, weight: .semibold)
                Text(fuel.label.map { "\($0) on OneProvider" } ?? "Your OneProvider balance shows here once Rocket can read it.")
                    .tkFont(12).foregroundStyle(.secondary).monospacedDigit()
            }
        }
        .padding(.leading, 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Fuel: " + (fuel.label ?? "balance not read yet"))
    }
}

struct ModePill: View {
    @Binding var mode: BuildMode
    @Environment(Appearance.self) private var appearance

    var body: some View {
        HStack(spacing: 2) {
            ForEach(BuildMode.allCases, id: \.self) { m in
                Button {
                    withAnimation(.snappy) { mode = m }
                } label: {
                    Text(m.title)
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14)
                        .frame(minHeight: 36)
                        .foregroundStyle(mode == m ? appearance.onAccent : .primary)
                        .background(Capsule().fill(mode == m ? AnyShapeStyle(appearance.accentGradient) : AnyShapeStyle(Color.clear)))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Color(uiColor: .tertiarySystemFill), in: Capsule())
        .sensoryFeedback(.selection, trigger: mode)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Build mode")
    }
}

struct ProjectBadge: View {
    var name: String
    var size: CGFloat = 42
    @Environment(Appearance.self) private var appearance

    /// A plain initial: primary text on a neutral fill with a hairline, no colours.
    var body: some View {
        Text(String(name.prefix(1)).uppercased())
            .font(.system(size: size * 0.42, weight: .semibold, design: .rounded))
            .foregroundStyle(.primary)
            .frame(width: size, height: size)
            .background(Circle().fill(Color.primary.opacity(0.07)))
            .overlay(Circle().strokeBorder(Color.primary.opacity(0.1)))
    }
}

/// Step 8: bring in a project from a ZIP or a GitHub address. The build computer unpacks it with
/// strict checks; its own rules, hooks and workflows are switched off until the owner looks at them.
struct ImportSheet: View {
    var done: (Project) -> Void
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.dismiss) private var dismiss
    enum Source: String, CaseIterable { case zip = "ZIP file", github = "GitHub" }
    @State private var source: Source = LaunchOptions.screen == "home-import-github" ? .github : .zip
    @State private var name = ""
    @State private var url = ""
    @State private var zip: (name: String, data: Data)?
    @State private var picking = false
    @State private var working = false

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Bring in a project").tkFont(24, weight: .semibold)
                    Spacer()
                    GlassCircle(systemName: "xmark", label: "Close") { dismiss() }
                }
                .padding(.bottom, 4)
                Text("From a ZIP file or one of your GitHub repos.").tkFont(15).foregroundStyle(t.secondary)
                Picker("From", selection: $source) { ForEach(Source.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                    .pickerStyle(.segmented)
                    .padding(.top, 6)
                if source == .github {
                    GitHubRepoPicker(url: $url, name: $name)
                } else {
                VStack(alignment: .leading, spacing: 0) {
                    TextField("Name (optional)", text: $name)
                        .tkFont(16).padding(.horizontal, 16).frame(minHeight: 54)
                    Rectangle().fill(t.hairline).frame(height: 1).padding(.leading, 16)
                    if source == .zip {
                        Button { picking = true } label: {
                            HStack {
                                Image(systemName: zip == nil ? "folder" : "doc.zipper").foregroundStyle(appearance.accentColor)
                                Text(zip?.name ?? "Choose a ZIP").foregroundStyle(t.text)
                                Spacer()
                                Image(systemName: "chevron.right").tkFont(12, weight: .semibold).foregroundStyle(t.tertiary)
                            }
                            .tkFont(16).padding(.horizontal, 16).frame(minHeight: 54).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(t.surface))
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(t.hairline))
                }
                Button {
                    working = true
                    Task {
                        let p = await model.importProject(name: finalName, zip: source == .zip ? zip?.data : nil,
                                                          githubURL: source == .github ? githubURL : nil)
                        working = false
                        if let p { done(p) }
                    }
                } label: {
                    Group { if working { ProgressView().tint(appearance.onAccent) } else { Text("Bring it in") } }
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(AccentPillStyle(height: 52))
                .disabled(!ready || working)
                .padding(.top, 8)
            }
            .padding(20)
        }
        .scrollIndicators(.hidden)
        .presentationCornerRadius(40)
        .presentationBackground(t.sheet)
        .sheet(isPresented: $picking) {
            // Every file shows; a folder comes in zipped, anything that isn't a ZIP is explained.
            DocumentPicker(multiple: false) { picked in
                guard let f = picked.first else { return }
                guard (f.name as NSString).pathExtension.lowercased() == "zip" else {
                    model.problem = FriendlyError("Pick a ZIP of the app, or its folder.", action: "OK"); return
                }
                if f.data.count > 100 * 1024 * 1024 { model.problem = FriendlyError("That ZIP is over 100 MB.", action: "OK"); return }
                zip = (f.name, f.data)
                if name.isEmpty { name = ((f.name as NSString).deletingPathExtension).replacingOccurrences(of: "-", with: " ").capitalized }
            }
            .ignoresSafeArea()
        }
    }

    /// Accepts "owner/repo", "github.com/owner/repo" or a full https address.
    private var githubURL: String {
        var u = url.trimmingCharacters(in: .whitespaces)
        if u.hasPrefix("http://") { u = "https://" + u.dropFirst(7) }
        if !u.hasPrefix("https://") { u = u.hasPrefix("github.com/") ? "https://" + u : "https://github.com/" + u }
        return u
    }

    private var finalName: String {
        let n = name.trimmingCharacters(in: .whitespaces)
        if !n.isEmpty { return n }
        return url.split(separator: "/").last.map { String($0).replacingOccurrences(of: ".git", with: "") } ?? "Imported app"
    }

    private var ready: Bool {
        switch source {
        case .zip: return zip != nil
        case .github:
            let u = githubURL.lowercased()
            return u.hasPrefix("https://github.com/") && u.split(separator: "/").count >= 4
        }
    }
}

/// The signing certificate ends soon (read from Rocket's own profile): an inline note 30, 7 and 1 day ahead.
/// Dismissing hides it until the next step.
struct CertificateBanner: View {
    @State private var days: Int? = LaunchOptions.screen == "home-cert-expiring" ? 6 : SigningProfile.load()?.daysLeft()
    @AppStorage("certWarnDismissedStep") private var dismissedStep = 0

    var body: some View {
        if let days, let text = CertificateWarning.message(daysLeft: days), dismissedStep != CertificateWarning.step(daysLeft: days) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "checkmark.seal.fill").foregroundStyle(.orange)
                Text(text).tkFont(13).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Button { dismissedStep = CertificateWarning.step(daysLeft: days) } label: {
                    Image(systemName: "xmark").font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                }
                .frame(minWidth: 32, minHeight: 32).accessibilityLabel("Hide")
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .accessibilityIdentifier("certificateBanner")
        }
    }
}
