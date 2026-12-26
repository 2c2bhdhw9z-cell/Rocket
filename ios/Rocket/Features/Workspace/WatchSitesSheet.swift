import SwiftUI
import RocketCore

/// Intelligence: public pages you watch for this project. A daily check in your rocket-data
/// repository saves what changed; Rocket writes a short note when you next open the app.
struct WatchSitesSheet: View {
    let project: Project
    var onPlanned: () -> Void = {}
    @Environment(AppModel.self) private var model
    @State private var newLink = ""
    @State private var busy = false
    @State private var problem: String?
    @State private var planning: String?

    private var links: [Intelligence.Link] { model.intelligence.links.filter { $0.slug == project.slug } }
    private var notes: [Intelligence.Note] { model.intelligence.notes.filter { $0.slug == project.slug } }

    var body: some View {
        RKForm {
            ForEach(notes) { n in
                VStack(alignment: .leading, spacing: 10) {
                    Text(URL(string: n.url)?.host?.replacingOccurrences(of: "www.", with: "") ?? n.url).tkFont(15).foregroundStyle(Color.soft)
                    Text(n.text).tkFont(17).foregroundStyle(Color.ink).fixedSize(horizontal: false, vertical: true)
                    if n.milestoneId != nil {
                        StatusLine(ic: "plan", title: "In your plan", word: "Added", pulse: .done)
                    } else {
                        Button {
                            planning = n.id
                            Task {
                                do { try await model.planBetterVersion(n); onPlanned() }
                                catch let f as FriendlyError { problem = f.message } catch { problem = error.localizedDescription }
                                planning = nil
                            }
                        } label: { if planning == n.id { ProgressView() } else { Text("Plan a better version") } }
                        .buttonStyle(PillButtonStyle())
                        .disabled(planning != nil)
                    }
                }
                .card()
            }
            if !links.isEmpty {
                RKSection("Pages you watch") {
                    ForEach(links) { l in
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(l.host)
                                Text(statusLine(l)).tkFont(14.5).foregroundStyle(model.intelligence.status[l.id]?.ok == false ? Color.need : Color.soft)
                            }
                            Spacer(minLength: 8)
                            Button { Task { await save(links.filter { $0.id != l.id }.map(\.url)) } } label: { Image(ic: "close").icon(18).foregroundStyle(Color.faint).frame(width: 44, height: 44) }
                                .buttonStyle(.plain).accessibilityLabel("Stop watching \(l.host)").disabled(busy)
                        }
                    }
                }
            }
            HStack(spacing: 8) {
                TextField("Page link", text: $newLink, prompt: Text(verbatim: "https://a-page-to-watch.com"))
                    .tkFont(17).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .onSubmit { Task { await addLink() } }
                if busy { ProgressView() }
                else if newLink.hasPrefix("https://") || newLink.hasPrefix("http://") {
                    Button("Watch") { Task { await addLink() } }.buttonStyle(PillButtonStyle(prominent: true))
                }
            }
            .fieldWell()
            if let problem { QuietNote(text: problem).padding(.horizontal, 6) }
            RKFootnote("Rocket looks at these public pages once a day and tells you what changed when you open the app.")
        }
        .pageHeader("Watch sites")
        .tkSheet()
        .task { await model.loadIntelligence() }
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
