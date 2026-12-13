import SwiftUI
import RocketCore

/// Helpers: small checks that run after each build, when a screen changes, once a day, or when
/// you tap Run. They only report; they never change, delete or publish anything.
struct HelpersSheet: View {
    let slug: String
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var helpers: [HelperItem] = []
    @State private var original: [HelperItem] = []
    @State private var runs: [HelperRunItem] = []
    @State private var loading = true
    @State private var busy = false
    @State private var problem: String?
    @State private var adding = false
    @State private var shown: HelperRunItem?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if helpers.isEmpty && !loading {
                        Text("No helpers yet. Add one to check the app after every build, or once a day.").foregroundStyle(.secondary).tkFont(14)
                    }
                    ForEach(helpers) { h in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(h.name).tkFont(15, weight: .medium)
                            Text("\(h.when.title) · \(h.check)").tkFont(12).foregroundStyle(.secondary)
                            if let last = runs.first(where: { $0.helperId == h.id }) {
                                Button { shown = last } label: {
                                    Label(last.ok ? "Passed \(Self.ago(last.date))" : "Found a problem \(Self.ago(last.date))",
                                          systemImage: last.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                                        .tkFont(12).foregroundStyle(last.ok ? Color.green : Color.orange)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .swipeActions {
                            Button(role: .destructive) { helpers.removeAll { $0.id == h.id } } label: { Label("Remove", systemImage: "trash") }
                            if helpers == original {
                                Button { Task { await run(h.id) } } label: { Label("Run", systemImage: "play.fill") }.tint(.primary)
                            }
                        }
                    }
                    Button { adding = true } label: { Label("Add a helper", systemImage: "plus") }
                        .disabled(helpers.count >= 12)
                } footer: {
                    Text("Helpers run on your preview computer and only report what they find. Nothing is changed, deleted or published.")
                }
                if helpers == original, !helpers.isEmpty {
                    Section { Button { Task { await run(nil) } } label: { Label("Run all now", systemImage: "play.circle") }.disabled(busy) }
                }
                if let problem { Section { Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange).tkFont(14) } }
            }
            .overlay { if loading { ProgressView() } }
            .navigationTitle("Helpers")
            .tkOpaqueSheet()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if busy { ProgressView() } else { Button("Save") { Task { await save() } }.disabled(loading || helpers == original) }
                }
            }
            .sheet(isPresented: $adding) { AddHelperSheet { helpers.append($0) } }
            .sheet(item: $shown) { r in
                NavigationStack {
                    ScrollView { Text(r.output.isEmpty ? "No output." : r.output).font(.system(.footnote, design: .monospaced)).textSelection(.enabled).padding() }
                        .navigationTitle(r.name).navigationBarTitleDisplayMode(.inline)
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { shown = nil } } }
                }
                .presentationDetents([.medium, .large])
            }
            .task { await load() }
        }
    }

    static func ago(_ d: Date?) -> String {
        guard let d else { return "" }
        return RelativeDateTimeFormatter().localizedString(for: d, relativeTo: Date())
    }

    private func load() async {
        do { (helpers, runs) = try await model.loadHelpers(slug); original = helpers }
        catch let f as FriendlyError { problem = f.message } catch { problem = error.localizedDescription }
        loading = false
    }

    private func save() async {
        busy = true; problem = nil
        defer { busy = false }
        do { try await model.saveHelpers(slug, helpers); original = helpers }
        catch let f as FriendlyError { problem = f.message } catch { problem = error.localizedDescription }
    }

    private func run(_ id: String?) async {
        busy = true; problem = nil
        defer { busy = false }
        do { try await model.runHelpers(slug, id: id); problem = nil }
        catch let f as FriendlyError { problem = f.message } catch { problem = error.localizedDescription }
    }
}

struct AddHelperSheet: View {
    var add: (HelperItem) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var check = HelperItem.checks[0].command
    @State private var when: HelperItem.When = .afterTask
    @State private var name = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Check that") {
                    Picker("Check", selection: $check) {
                        ForEach(HelperItem.checks, id: \.command) { Text($0.title).tag($0.command) }
                    }
                    .pickerStyle(.inline).labelsHidden()
                }
                Section("When") {
                    Picker("When", selection: $when) {
                        ForEach(HelperItem.When.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.inline).labelsHidden()
                }
                Section("Name (optional)") {
                    TextField(HelperItem.checks.first { $0.command == check }?.title ?? "", text: $name)
                }
            }
            .navigationTitle("Add a helper")
            .tkOpaqueSheet()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        let title = name.trimmingCharacters(in: .whitespaces)
                        add(HelperItem(name: title.isEmpty ? (HelperItem.checks.first { $0.command == check }?.title ?? check) : String(title.prefix(60)), when: when, check: check))
                        dismiss()
                    }
                }
            }
        }
    }
}
