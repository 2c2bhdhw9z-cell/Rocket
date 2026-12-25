import SwiftUI
import RocketCore

extension AppModel {
    var backupTitle: String {
        guard let id = settings.backupConnection, let c = settings.connections.first(where: { $0.id == id }) else { return "Off" }
        return settings.backupModel.map { "\(c.name) · \($0)" } ?? c.name
    }
}

/// Other AI connections and the backup used when OneProvider has a problem.
struct ConnectionsView: View {
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @State private var adding: AIConnection.Preset?

    var body: some View {
        List {
            Section {
                ForEach(model.settings.connections) { c in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(c.name).font(.body)
                        Text(c.baseURL).font(.footnote).foregroundStyle(Color.soft).lineLimit(1)
                    }
                    .swipeActions {
                        Button("Remove", role: .destructive) { Task { await model.removeConnection(c) } }
                    }
                }
                Menu {
                    ForEach(AIConnection.Preset.allCases, id: \.self) { p in
                        Button(AIConnection.make(p).name) { adding = p }
                    }
                } label: { Label("Add a connection", ic: "plus") }
                .foregroundStyle(appearance.accentText)
                .accessibilityIdentifier("addConnection")
            } header: { Text("Connections") } footer: {
                Text("Rocket checks each key by listing the service's models, then locks it away. The build computer never sees it.")
            }

            if !model.settings.connections.isEmpty {
                Section {
                    Picker("Backup", selection: Binding(get: { model.settings.backupConnection ?? "" }, set: { v in
                        Task { await model.updateSettings("rocket: backup connection") { s in
                            s.backupConnection = v.isEmpty ? nil : v
                            s.backupModel = nil
                        } }
                    })) {
                        Text("Off").tag("")
                        ForEach(model.settings.connections) { Text($0.name).tag($0.id) }
                    }
                    if let id = model.settings.backupConnection {
                        Picker("Model", selection: Binding(get: { model.settings.backupModel ?? "" }, set: { v in
                            Task { await model.updateSettings("rocket: backup model") { $0.backupModel = v.isEmpty ? nil : v } }
                        })) {
                            Text("Choose").tag("")
                            ForEach(model.connectionModels[id] ?? [model.settings.backupModel].compactMap { $0 }, id: \.self) { Text($0).tag($0) }
                        }
                    }
                } header: { Text("Backup") } footer: {
                    Text("When OneProvider is down, busy or out of balance, Rocket carries on with the backup and says so in the chat.")
                }
            }
        }
        .navigationTitle("Backup AI")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $adding) { AddConnectionSheet(preset: $0) }
    }
}

extension AIConnection.Preset: Identifiable { public var id: String { rawValue } }

struct AddConnectionSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let preset: AIConnection.Preset
    @State private var name = ""
    @State private var address = ""
    @State private var wire: AIConnection.Wire = .openai
    @State private var key = ""
    @State private var checking = false
    @State private var problem: String?

    private var draft: AIConnection { AIConnection.make(preset, name: name, baseURL: address, wire: wire) }

    var body: some View {
        NavigationStack {
            Form {
                if preset == .custom {
                    Section {
                        TextField("Name", text: $name)
                        TextField("https://…/v1", text: $address).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                        Picker("Speaks", selection: $wire) {
                            Text("OpenAI style").tag(AIConnection.Wire.openai)
                            Text("Anthropic style").tag(AIConnection.Wire.anthropic)
                        }
                    }
                }
                Section {
                    SecureField("Key", text: $key).textInputAutocapitalization(.never).autocorrectionDisabled()
                } footer: {
                    if let problem { Text(problem).foregroundStyle(Color.bad) }
                }
            }
            .navigationTitle(draft.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if checking { ProgressView() } else {
                        Button("Check and save") {
                            checking = true; problem = nil
                            Task {
                                do { try await model.addConnection(draft, key: key); dismiss() }
                                catch { problem = (error as? FriendlyError)?.message ?? error.localizedDescription }
                                checking = false
                            }
                        }
                        .disabled(key.isEmpty || (preset == .custom && !draft.isValid))
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// The E2B credit gauge: an estimate (E2B has no balance API), measured against the credit you started with.
struct E2BCreditCard: View {
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme
    @State private var startText = ""

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        let l = model.e2bCredit
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SettingsRow("E2B credit left", "cpu", .blue)
                Spacer()
                Text(String(format: "about $%.2f", l.leftUsd)).foregroundStyle(l.warning == nil ? t.secondary : Color.need).monospacedDigit()
            }
            ProgressView(value: min(l.usedUsd, l.startingCredit), total: max(l.startingCredit, 0.01))
                .tint(l.warning == nil ? appearance.accentColor : Color.need)
            HStack {
                Text("Started with").tkFont(15)
                Spacer()
                Text("$").foregroundStyle(t.secondary)
                TextField("100", text: $startText).keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 80)
                    .onSubmit { if let v = Double(startText.replacingOccurrences(of: ",", with: ".")) { model.setStartingCredit(v) } }
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(t.raised))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(t.hairline))
        .onAppear { startText = String(format: "%.0f", l.startingCredit) }
        Text("An estimate: Rocket adds up the time your build computers run at E2B's prices. Setting a new starting amount starts the count again. It warns below $20.")
            .tkFont(12).foregroundStyle(Color.soft).padding(.horizontal, 6).fixedSize(horizontal: false, vertical: true)
    }
}
