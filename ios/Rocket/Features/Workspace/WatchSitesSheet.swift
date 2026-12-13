import SwiftUI
import RocketCore

/// Intelligence: public pages you watch for this project. A daily check in your rocket-data
/// repository saves what changed; Rocket writes a short note when you next open the app.
struct WatchSitesSheet: View {
    let project: Project
    var onPlanned: () -> Void = {}
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var newLink = ""
    @State private var busy = false
    @State private var problem: String?
    @State private var planning: String?

    private var links: [Intelligence.Link] { model.intelligence.links.filter { $0.slug == project.slug } }
    private var notes: [Intelligence.Note] { model.intelligence.notes.filter { $0.slug == project.slug } }

    var body: some View {
        NavigationStack {
            List {
                if !notes.isEmpty {
                    Section("What changed") {
                        ForEach(notes) { n in
                            VStack(alignment: .leading, spacing: 8) {
                                Text(URL(string: n.url)?.host?.replacingOccurrences(of: "www.", with: "") ?? n.url).tkFont(12, weight: .semibold).foregroundStyle(.secondary)
                                Text(n.text).tkFont(15).fixedSize(horizontal: false, vertical: true)
                                if n.milestoneId != nil {
                                    Label("On your Roadmap", systemImage: "checkmark.circle.fill").tkFont(13).foregroundStyle(.green)
                                } else {
                                    Button {
                                        planning = n.id
                                        Task {
                                            do { try await model.planBetterVersion(n); onPlanned() }
                                            catch let f as FriendlyError { problem = f.message } catch { problem = error.localizedDescription }
                                            planning = nil
                                        }
                                    } label: {
                                        HStack { Text("Plan a Better Version"); if planning == n.id { ProgressView() } }
                                            .frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(AccentPillStyle(height: 38))
                                    .disabled(planning != nil)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
                Section {
                    ForEach(links) { l in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(l.host).tkFont(15)
                            Text(statusLine(l)).tkFont(12).foregroundStyle(model.intelligence.status[l.id]?.ok == false ? Color.orange : Color.secondary)
                        }
                        .swipeActions {
                            Button(role: .destructive) { Task { await save(links.filter { $0.id != l.id }.map(\.url)) } } label: { Label("Stop watching", systemImage: "trash") }
                        }
                    }
                    HStack {
                        TextField("Page link", text: $newLink, prompt: Text(verbatim: "https://a-site-you-want-to-watch.com"))
                            .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                            .onSubmit { Task { await addLink() } }
                        Button("Watch") { Task { await addLink() } }
                            .disabled(busy || !(newLink.hasPrefix("https://") || newLink.hasPrefix("http://")))
                    }
                } header: { Text("Pages you watch") } footer: {
                    Text("Once a day, a job in your private rocket-data repository checks these public pages (it follows each site's robots.txt). Your AI key never goes to GitHub: Rocket writes the notes on your build computer when you open the app. Page text is treated as information, never as instructions.")
                }
                if let problem { Section { Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange).tkFont(14) } }
            }
            .navigationTitle("Watch sites")
            .tkOpaqueSheet()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                if busy { ToolbarItem(placement: .principal) { ProgressView() } }
            }
            .task { await model.loadIntelligence() }
        }
    }

    private func statusLine(_ l: Intelligence.Link) -> String {
        guard let s = model.intelligence.status[l.id] else { return "First check within a day" }
        let when = ISO8601DateFormatter.flexible(s.at).map { RelativeDateTimeFormatter().localizedString(for: $0, relativeTo: Date()) } ?? ""
        if !s.ok { return "Couldn't check: \(s.error ?? "unknown problem")" }
        return s.changed == true ? "Changed at the last check, \(when)" : "Checked \(when), no change"
    }

    private func addLink() async {
        let u = newLink.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !u.isEmpty else { return }
        await save(links.map(\.url) + [u])
        if problem == nil { newLink = "" }
    }

    private func save(_ urls: [String]) async {
        busy = true; problem = nil
        defer { busy = false }
        do { try await model.setWatched(project.slug, urls: urls) }
        catch let f as FriendlyError { problem = f.message } catch { problem = error.localizedDescription }
    }
}
