import SwiftUI
import RocketCore

/// AI services: where Rocket's models come from. OneProvider is built in (your key, your fuel); others (Anthropic,
/// OpenAI, Google, Mistral…) connect through Fly.io, where their key stays, and their models join the list.
struct AIProvidersPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var changingKey = false
    @State private var refreshing = false
    @State private var awaitingReturn = false
    @State private var opened: FlyConnection?
    /// Adding a service Fly.io has no ready-made connector for (nil provider: any other one).
    @State private var addingCustom: CustomChoice?

    var body: some View {
        RKForm {
            RKGroup {
                Button { changingKey = true } label: {
                    ServiceRow(key: "oneprovider", name: "OneProvider", about: oneProviderLine, value: key.0, valueColor: key.1 ?? .soft)
                }
                .buttonStyle(.plain)
            }
            if let w = model.keyBalance?.warning() { QuietNote(text: w).padding(.horizontal, 6) }

            if let c = model.flyCatalog {
                if !c.yourAIProviders.isEmpty {
                    TKCaps("Connected")
                    RKGroup {
                        ForEach(Array(c.yourAIProviders.enumerated()), id: \.element.id) { i, p in
                            if i > 0 { RKDivider(inset: 70) }
                            Button { opened = p } label: { connectedRow(p) }.buttonStyle(.plain)
                        }
                    }
                }
                let addable = c.aiProviders().filter { !c.isConnected($0.provider) }
                TKCaps("Add another")
                RKGroup {
                    ForEach(addable) { p in
                        Button {
                            guard let raw = p.setupUrl, let u = URL(string: raw) else { return }
                            awaitingReturn = true
                            openURL(u)
                        } label: { ServiceRow(key: p.provider, name: p.name, about: p.description, action: "Connect") }
                            .buttonStyle(.plain).accessibilityLabel("Connect \(p.name)")
                        RKDivider(inset: 70)
                    }
                    // Services Fly.io has no ready-made connector for, and any other one with an OpenAI-style address.
                    ForEach(c.moreToAdd) { m in
                        Button { addingCustom = CustomChoice(provider: m) } label: { ServiceRow(key: m.key, name: m.name, about: m.description, action: "Add") }.buttonStyle(.plain)
                        RKDivider(inset: 70)
                    }
                    Button { addingCustom = CustomChoice(provider: nil) } label: {
                        ServiceRow(key: "custom_api", name: "Other service", about: "Any AI service with an OpenAI-style address", action: "Add")
                    }
                    .buttonStyle(.plain)
                }
                RKFootnote("Fly.io's page opens, where you paste that service's key once. The key stays there; Rocket never holds it.")
            } else if let p = model.flyProblem {
                QuietNote(text: p).padding(.horizontal, 6)
            } else {
                PageNote().frame(height: 160)
            }

            Button {
                refreshing = true
                Task {
                    await model.buildComputer.loadModels(model)
                    await model.loadFly()
                    refreshing = false
                }
            } label: { if refreshing { ProgressView() } else { Text("Refresh models") } }
            .buttonStyle(SecondaryButtonStyle())
            .disabled(refreshing)
        }
        .refreshable { await model.loadFly() }
        .pageHeader("AI services", leading: .back)
        .task {
            await model.loadKeyBalance()
            if model.flyCatalog == nil { await model.loadFly() }
            if model.demo, LaunchOptions.screen == "settings-ai-service" { opened = FlyCatalog.demoVilao }
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active, awaitingReturn else { return }
            awaitingReturn = false
            Task { await model.loadFly() }
        }
        .shortSheet(item: $opened) { c in FlyConnectionSheet(connection: c) }
        .sheet(item: $addingCustom, onDismiss: { Task { await model.loadFly() } }) { choice in
            CustomProviderSheet(provider: choice.provider, setupUrl: model.flyCatalog?.customSetupUrl) { awaitingReturn = true }
        }
        .sheet(isPresented: $changingKey) {
            KeysForm(buttonTitle: "Save key", onSaved: { changingKey = false })
                .pageHeader("OneProvider key")
                .tkSheet()
        }
    }

    private var oneProviderLine: String {
        if let p = model.buildComputer.modelsProblem { return p }
        let n = model.buildComputer.oneProviderModels.count
        return n > 0 ? "\(n) models" : "Your AI key"
    }

    private var key: (String, Color?) {
        if let b = model.keyBalance, b.warning() != nil {
            return (b.expiresAt.map { $0 <= Date() ? "Ran out" : "Until \($0.formatted(.dateTime.day().month(.abbreviated)))" } ?? "Paused", .need)
        }
        return model.demo || Keychain.has(.oneproviderKey) ? ("Saved", nil) : ("Not set", .need)
    }

    private func connectedRow(_ p: FlyConnection) -> some View {
        let count = model.buildComputer.flyModels.filter { FlyModels.split($0.id)?.connection == p.id }.count
        let problem = model.flyModelProblems[p.id]
        return ServiceRow(key: p.provider, name: p.name, about: problem ?? (count > 0 ? "\(count) models" : "Reading its models…"), logo: p.logo, aboutColor: problem == nil ? .soft : .need)
    }
}

/// A company or service: its logo, name, one line, and what tapping does.
struct ServiceRow: View {
    var key: String
    var name: String
    var about: String
    var logo: String?
    var action: String?
    var aboutColor: Color = .soft
    /// A word before the arrow ("Saved").
    var value: String?
    var valueColor: Color = .soft

    var body: some View {
        HStack(spacing: 14) {
            ConnectorLogo(provider: key, logo: logo)
            VStack(alignment: .leading, spacing: 1) {
                Text(name).tkFont(17).foregroundStyle(Color.ink).lineLimit(1)
                Text(about).tkFont(14.5).foregroundStyle(aboutColor).lineLimit(aboutColor == .soft ? 2 : 5)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 8)
            if let action {
                Text(action).tkFont(15, weight: .semibold).foregroundStyle(Color.ink).fixedSize()
                    .padding(.horizontal, 14).frame(minHeight: 34).background(Color.ink.opacity(0.1), in: Capsule())
            } else {
                if let value { Text(value).tkFont(16).foregroundStyle(valueColor).lineLimit(1).fixedSize() }
                Image(ic: "go").icon(16).foregroundStyle(Color.faint)
            }
        }
        .padding(.leading, 14).padding(.trailing, 12).padding(.vertical, 10)
        .frame(minHeight: 66)
        .contentShape(Rectangle())
    }
}

struct CustomChoice: Identifiable {
    var provider: MoreAIProvider?
    var id: String { provider?.key ?? "other" }
}

/// Numbered steps, one line each.
struct NumberedSteps: View {
    var steps: [String]
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(steps.enumerated()), id: \.offset) { i, s in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text("\(i + 1)").tkFont(14, weight: .semibold).monospacedDigit().foregroundStyle(Color.ink)
                        .frame(width: 26, height: 26).background(Circle().fill(Color.ink.opacity(0.1)))
                    Text(s).tkFont(16).foregroundStyle(Color.ink).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// Adding an AI service as a Fly.io custom connection: Rocket copies its address, Fly.io's page takes the address and
/// your key (the key stays with Fly.io), and back in Rocket its models show up by themselves.
struct CustomProviderSheet: View {
    let provider: MoreAIProvider?
    let setupUrl: String?
    var opened: () -> Void
    @Environment(\.openURL) private var openURL
    @State private var address = ""
    @State private var copied = false
    @FocusState private var focused: Bool

    var body: some View {
        let name = provider?.name ?? "your service"
        let ready = provider != nil || address.hasPrefix("https://")
        RKForm {
            if provider == nil {
                VStack(alignment: .leading, spacing: 9) {
                    TextField("https://api.example.com/v1", text: $address)
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                        .tkFont(17).focused($focused).fieldWell(focused: focused)
                    RKFootnote("The address its API starts with. It's in the service's API docs.")
                }
            }
            NumberedSteps(steps: [
                provider?.keysUrl == nil ? "Have your \(name) key ready." : "Copy your \(name) key.",
                "On Fly.io, paste the address Rocket copied as the Base URL, and your key as the token. Leave the rest and save.",
                "Come back to Rocket. Its models show up by themselves.",
            ])
            .card()
            if let k = provider?.keysUrl, let u = URL(string: k) {
                Button("Get my \(name) key") { openURL(u) }.buttonStyle(SecondaryButtonStyle())
            }
            Button(copied ? "Address copied. Open Fly.io" : "Copy the address and open Fly.io") {
                let base = (provider?.baseUrl ?? address).trimmingCharacters(in: .whitespacesAndNewlines)
                UIPasteboard.general.string = base
                copied = true
                guard let raw = setupUrl, var c = URLComponents(string: raw) else { return }
                // Fly.io may fill these in itself; either way the address is on the clipboard.
                c.queryItems = (c.queryItems ?? []) + [URLQueryItem(name: "base_api_url", value: base), URLQueryItem(name: "name", value: "rocket-ai-\(provider?.key ?? URL(string: base)?.host ?? "custom")")]
                if let u = c.url { opened(); openURL(u) }
            }
            .buttonStyle(AccentButtonStyle())
            .disabled(!ready)
            RKFootnote("The key stays with Fly.io. Rocket never holds it.")
        }
        .pageHeader("Add \(provider?.name ?? "a service")")
        .tkSheet()
    }
}
