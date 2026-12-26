import SwiftUI
import RocketCore

/// Checks: small helpers that run after each build, when a screen changes, once a day, or when you tap Run.
/// They only report; they never change, delete or publish anything.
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
        RKForm {
            if loading {
                PageNote()
            } else {
                if !helpers.isEmpty {
                    RKGroup {
                        ForEach(Array(helpers.enumerated()), id: \.element.id) { i, h in
                            if i > 0 { RKDivider() }
                            row(h)
                        }
                    }
                }
                RKGroup {
                    Button { adding = true } label: { RKRow(icon: "plus", title: "Add a check", accessory: .plain) }.disabled(helpers.count >= 12)
                    if helpers == original, !helpers.isEmpty {
                        RKDivider()
                        Button { Task { await run(nil) } } label: { RKRow(icon: "play", title: "Run them all now", accessory: .plain) }.disabled(busy)
                    }
                }
                .buttonStyle(.plain)
                if let problem { QuietNote(text: problem).padding(.horizontal, 6) }
                RKFootnote("Rocket can check the app for you after every build, or once a day. Checks only tell you what they find; they never change anything.")
            }
        }
        .pageHeader("Checks", action: helpers == original && !busy ? nil : .init(title: "Save", busy: busy) { Task { await save() } })
        .tkSheet()
        .sheet(isPresented: $adding) { AddHelperSheet { helpers.append($0) } }
        .sheet(item: $shown) { r in
            RKForm { Text(r.output.isEmpty ? "It didn't say anything." : r.output).tkFont(14, design: .monospaced).foregroundStyle(Color.soft).textSelection(.enabled).card() }
                .pageHeader(r.name)
                .tkSheet()
                .presentationDetents([.medium, .large])
        }
        .task { await load() }
    }

    private func row(_ h: HelperItem) -> some View {
        let last = runs.first { $0.helperId == h.id }
        return Menu {
            if let last { Button { shown = last } label: { Label("What it found", ic: "page") } }
            if helpers == original { Button { Task { await run(h.id) } } label: { Label("Run it now", ic: "play") } }
            Button(role: .destructive) { helpers.removeAll { $0.id == h.id } } label: { Label("Remove", ic: "trash") }
        } label: {
            HStack(spacing: 14) {
                PulseRing(pulse: last.map { $0.ok ? .done : .need } ?? .next, size: 18).frame(width: 24)
                VStack(alignment: .leading, spacing: 1) {
                    Text(h.name).tkFont(17).foregroundStyle(Color.ink)
                    Text(last.map { $0.ok ? "Fine \(Self.ago($0.date))" : "Found something \(Self.ago($0.date))" } ?? h.when.title)
                        .tkFont(14.5).foregroundStyle(last?.ok == false ? Color.need : Color.soft)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Image(ic: "more").icon(18).foregroundStyle(Color.faint)
            }
            .padding(.horizontal, 16).padding(.vertical, 8).frame(minHeight: 58).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
        RKForm {
            RKSection("Check that") { RKChoices(options: HelperItem.checks.map { ($0.command, $0.title) }, selection: $check) }
            RKSection("When") { RKChoices(options: HelperItem.When.allCases.map { ($0, $0.title) }, selection: $when) }
            TextField("Name (optional)", text: $name).tkFont(17).fieldWell()
        }
        .pageHeader("Add a check", action: .init(title: "Add") {
            let title = name.trimmingCharacters(in: .whitespaces)
            add(HelperItem(name: title.isEmpty ? (HelperItem.checks.first { $0.command == check }?.title ?? check) : String(title.prefix(60)), when: when, check: check))
            dismiss()
        })
        .tkSheet()
    }
}
