import SwiftUI
import RocketCore

/// AI providers: where Rocket's models come from. OneProvider is built in (your key, your fuel); more providers
/// (Anthropic, OpenAI, Google, Mistral…) connect through Fly.io, where their key stays, and their models join the
/// model menu. Opened from Settings.
struct AIProvidersPage: View {
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var changingKey = false
    @State private var refreshing = false
    @State private var awaitingReturn = false
    @State private var opened: FlyConnection?
    /// Adding a provider Fly.io has no ready-made connector for (nil provider: any other one).
    @State private var addingCustom: CustomChoice?

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                FuelCard()
                if let w = model.keyBalance?.warning() {
                    Label(w, systemImage: "exclamationmark.triangle.fill")
                        .tkFont(14).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 6).padding(.top, 4)
                }

                TKCaps("Built in")
                RKGroup {
                    Button { changingKey = true } label: {
                        RKRow(icon: "sparkles", title: "OneProvider", subtitle: oneProviderLine, value: keyValue.0, valueColor: keyValue.1)
                    }
                    .buttonStyle(.plain)
                }
                RKFootnote("Your OneProvider key stays in this iPhone's Keychain for the model list and your balance. Rocket's computer uses its own copy, kept by Fly.io. Tap to change the key.")

                if let c = model.flyCatalog {
                    if !c.yourAIProviders.isEmpty {
                        TKCaps("Connected through Fly.io")
                        RKGroup {
                            ForEach(Array(c.yourAIProviders.enumerated()), id: \.element.id) { i, p in
                                Button { opened = p } label: { connectedRow(t, p) }.buttonStyle(.plain)
                                if i < c.yourAIProviders.count - 1 { RKDivider(inset: 70) }
                            }
                        }
                    }
                    let addable = c.aiProviders().filter { !c.isConnected($0.provider) }
                    if !addable.isEmpty {
                        TKCaps("Add a provider")
                        RKGroup {
                            ForEach(Array(addable.enumerated()), id: \.element.id) { i, p in
                                addRow(t, p)
                                if i < addable.count - 1 { RKDivider(inset: 70) }
                            }
                        }
                        RKFootnote("Connect opens Fly.io, where you paste that provider's key once. The key stays with Fly.io; Rocket's computer uses the provider through Fly.io and never holds it. Its models then show up in the model menu.")
                    }
                    // Providers Fly.io has no ready-made connector for, and any other one (any OpenAI-style address).
                    TKCaps("More providers")
                    RKGroup {
                        ForEach(c.moreToAdd) { m in
                            Button { addingCustom = CustomChoice(provider: m) } label: { moreRow(t, m.key, m.name, m.description) }
                                .buttonStyle(.plain)
                            RKDivider(inset: 70)
                        }
                        Button { addingCustom = CustomChoice(provider: nil) } label: { moreRow(t, "custom_api", "Other provider", "Any AI service with an OpenAI-style address") }
                            .buttonStyle(.plain)
                    }
                } else if let p = model.flyProblem {
                    Label(p, systemImage: "exclamationmark.triangle.fill").tkFont(14).foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true).padding(.top, 12)
                } else {
                    HStack(spacing: 10) { ProgressView(); Text("Getting the providers from Rocket's computer…").tkFont(14).foregroundStyle(t.secondary) }
                        .frame(maxWidth: .infinity).padding(.vertical, 30)
                }

                Button {
                    refreshing = true
                    Task {
                        await model.buildComputer.loadModels(model)
                        await model.loadFly()
                        refreshing = false
                    }
                } label: {
                    if refreshing { ProgressView() } else { Label("Refresh models", systemImage: "arrow.clockwise") }
                }
                .buttonStyle(SecondaryButtonStyle())
                .disabled(refreshing)
                .padding(.top, 14)
            }
            .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
        .refreshable { await model.loadFly() }
        .pageHeader("AI providers", leading: .back)
        .task {
            await model.loadKeyBalance()
            if model.flyCatalog == nil { await model.loadFly() }
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active, awaitingReturn else { return }
            awaitingReturn = false
            Task { await model.loadFly() }
        }
        .sheet(item: $opened) { c in FlyConnectionSheet(connection: c) }
        .sheet(item: $addingCustom, onDismiss: { Task { await model.loadFly() } }) { choice in
            CustomProviderSheet(provider: choice.provider, setupUrl: model.flyCatalog?.customSetupUrl) { awaitingReturn = true }
        }
        .sheet(isPresented: $changingKey) {
            NavigationStack {
                KeysForm(buttonTitle: "Save key", onSaved: { changingKey = false })
                    .pageHeader("OneProvider key", leading: .close, inline: true)
                    .tkPage()
            }
        }
    }

    private var oneProviderLine: String {
        let n = model.buildComputer.oneProviderModels.count
        if let p = model.buildComputer.modelsProblem { return p }
        return n > 0 ? "\(n) models" : "Your AI key"
    }

    private var keyValue: (String, Color?) {
        if let b = model.keyBalance, b.warning() != nil {
            return (b.expiresAt.map { $0 <= Date() ? "Ran out" : "Runs out \($0.formatted(date: .abbreviated, time: .omitted))" } ?? "Paused", Color.orange)
        }
        if model.demo || Keychain.has(.oneproviderKey) { return ("Saved", Color.green) }
        return ("Not set", Color.orange)
    }

    private func connectedRow(_ t: TK, _ p: FlyConnection) -> some View {
        let count = model.buildComputer.flyModels.filter { FlyModels.split($0.id)?.connection == p.id }.count
        let line = model.flyModelProblems[p.id] ?? (count > 0 ? "\(count) models in the model menu" : "Reading its models…")
        return HStack(spacing: 14) {
            ConnectorLogo(provider: p.provider, name: p.name, logo: p.logo)
            VStack(alignment: .leading, spacing: 2) {
                Text(p.name).tkFont(16, weight: .medium).foregroundStyle(t.text).lineLimit(1)
                Text(line).tkFont(13).foregroundStyle(model.flyModelProblems[p.id] == nil ? t.secondary : Color.orange).lineLimit(5).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(t.tertiary)
        }
        .padding(.horizontal, 14).frame(minHeight: 66).contentShape(Rectangle())
    }

    private func moreRow(_ t: TK, _ key: String, _ name: String, _ about: String) -> some View {
        HStack(spacing: 14) {
            ConnectorLogo(provider: key, name: name, logo: key)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).tkFont(16, weight: .medium).foregroundStyle(t.text).lineLimit(1)
                Text(about).tkFont(13).foregroundStyle(t.secondary).lineLimit(2)
            }
            Spacer(minLength: 8)
            Text("Add").tkFont(13, weight: .semibold).foregroundStyle(t.text)
                .padding(.horizontal, 13).frame(minHeight: 32)
                .background(Capsule().fill(t.text.opacity(t.dark ? 0.12 : 0.07)))
        }
        .padding(.horizontal, 14).frame(minHeight: 66).contentShape(Rectangle())
    }

    private func addRow(_ t: TK, _ p: FlyConnector) -> some View {
        Button {
            guard let raw = p.setupUrl, let u = URL(string: raw) else { return }
            awaitingReturn = true
            openURL(u)
        } label: {
            HStack(spacing: 14) {
                ConnectorLogo(provider: p.provider, name: p.name)
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.name).tkFont(16, weight: .medium).foregroundStyle(t.text).lineLimit(1)
                    Text(p.description).tkFont(13).foregroundStyle(t.secondary).lineLimit(2)
                }
                Spacer(minLength: 8)
                Text("Connect").tkFont(13, weight: .semibold).foregroundStyle(t.text)
                    .padding(.horizontal, 13).frame(minHeight: 32)
                    .background(Capsule().fill(t.text.opacity(t.dark ? 0.12 : 0.07)))
            }
            .padding(.horizontal, 14).frame(minHeight: 66).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Connect \(p.name)")
    }
}

struct CustomChoice: Identifiable {
    var provider: MoreAIProvider?
    var id: String { provider?.key ?? "other" }
}

/// Adding an AI provider as a Fly.io custom connection: Rocket copies its address, Fly.io's page takes the address and
/// your key (the key stays with Fly.io), and back in Rocket its models show up by themselves.
struct CustomProviderSheet: View {
    let provider: MoreAIProvider?
    let setupUrl: String?
    var opened: () -> Void
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss
    @State private var address = ""
    @State private var copied = false

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        let name = provider?.name ?? "your provider"
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 14) {
                        ConnectorLogo(provider: provider?.key ?? "custom_api", name: provider?.name ?? "Other", size: 52, logo: provider?.key)
                        Text(provider?.name ?? "Other provider").tkFont(20, weight: .semibold).foregroundStyle(t.text)
                        Spacer(minLength: 0)
                    }
                    if provider == nil {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Its address").tkFont(14, weight: .medium).foregroundStyle(t.secondary)
                            TextField("https://api.example.com/v1", text: $address)
                                .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                                .tkFont(16).padding(.horizontal, 14).frame(minHeight: 48)
                                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(t.raised))
                            Text("The address its OpenAI-style API starts with (it's in the provider's API docs).").tkFont(12).foregroundStyle(t.secondary)
                        }
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        step(t, 1, provider?.keysUrl == nil ? "Have your \(name) key ready." : "Copy your \(name) key.")
                        step(t, 2, "On Fly.io, paste the address Rocket copied as the Base URL, and your key as the token. Leave the rest as it is and save.")
                        step(t, 3, "Come back to Rocket. Its models show up in the model menu by themselves.")
                    }
                    if let k = provider?.keysUrl, let u = URL(string: k) {
                        Button { openURL(u) } label: { Label("Get my \(name) key", systemImage: "key") }
                            .buttonStyle(SecondaryButtonStyle())
                    }
                    Button {
                        let base = (provider?.baseUrl ?? address).trimmingCharacters(in: .whitespacesAndNewlines)
                        UIPasteboard.general.string = base
                        copied = true
                        guard let raw = setupUrl, var c = URLComponents(string: raw) else { return }
                        // Fly.io may fill these in itself; either way the address is on the clipboard.
                        c.queryItems = (c.queryItems ?? []) + [URLQueryItem(name: "base_api_url", value: base), URLQueryItem(name: "name", value: "rocket-ai-\(provider?.key ?? URL(string: base)?.host ?? "custom")")]
                        if let u = c.url { opened(); openURL(u) }
                    } label: { Label(copied ? "Address copied. Open Fly.io" : "Copy the address and open Fly.io", systemImage: "arrow.up.right") }
                        .buttonStyle(AccentButtonStyle(enabled: provider != nil || address.hasPrefix("https://")))
                        .disabled(provider == nil && !address.hasPrefix("https://"))
                    Text("The key stays with Fly.io. Rocket's computer uses \(name) through Fly.io and never holds it.")
                        .tkFont(13).foregroundStyle(t.secondary).fixedSize(horizontal: false, vertical: true)
                }
                .padding(20)
            }
            .navigationTitle("Add \(provider?.name ?? "a provider")")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .tkOpaqueSheet()
        }
        .presentationDetents([.large])
    }

    private func step(_ t: TK, _ n: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(n)").tkFont(13, weight: .bold).foregroundStyle(t.text)
                .frame(width: 26, height: 26).background(Circle().fill(t.text.opacity(0.1)))
            Text(text).tkFont(15).foregroundStyle(t.text.opacity(0.9)).fixedSize(horizontal: false, vertical: true)
        }
    }
}
