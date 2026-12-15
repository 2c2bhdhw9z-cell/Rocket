import SwiftUI
import RocketCore

/// Apps: everything you've made, as a grid of previews (the live app when it's on the web), pinned ones first.
/// Hold one for Pin, Rename and Delete. Empty, it shows how to make the first one.
struct AppsView: View {
    @Binding var path: NavigationPath
    /// Goes to Home to describe a new app.
    var newApp: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme
    @State private var renaming: Project?
    @State private var newName = ""
    @State private var deleting: Project?
    @State private var searching = false
    @State private var importing = false

    var body: some View {
        let list = model.projects.visible
        GeometryReader { g in
            ScrollView {
                if list.isEmpty {
                    RKEmptyState(icons: ["calendar", "cart", "gamecontroller", "trophy", "book"],
                                 title: "Make your first app",
                                 text: "Describe it on Home and Rocket plans it, builds it and keeps it on your GitHub.") {
                        VStack(spacing: 10) {
                            Button("New app", action: newApp).buttonStyle(CompactCapsuleStyle(prominent: true))
                            Button("Bring in a project") { importing = true }.buttonStyle(CompactCapsuleStyle(prominent: false))
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: max(0, g.size.height * 0.8))
                } else {
                    // Two across when upright; sideways, as many as fit at about 200 points each.
                    let cols = max(2, Int((g.size.width - 32) / 200))
                    let w = max(120, floor((g.size.width - 32 - 14 * CGFloat(cols - 1)) / CGFloat(cols)))
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(w), spacing: 14, alignment: .top), count: cols),
                              alignment: .leading, spacing: 24) {
                        ForEach(list) { p in
                            Button { path.append(p) } label: { AppCard(project: p, width: w) }
                                .buttonStyle(.plain)
                                .contextMenu { menu(p) }
                                .accessibilityLabel("Open \(p.name)")
                        }
                    }
                    .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 28)
                }
            }
            .scrollIndicators(.hidden)
        }
        .tabHeader(TabTopBar(title: "Apps") { trailing })
        .sheet(isPresented: $searching) {
            ProjectSearchSheet(projects: list, open: { p in searching = false; path.append(p) }, bringIn: { searching = false; importing = true })
        }
        .sheet(isPresented: $importing) {
            ImportSheet { p in importing = false; path.append(p) }
        }
        .alert("Rename app", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $newName)
            Button("Save") { if let r = renaming { model.rename(r, to: newName) }; renaming = nil }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
        .confirmationDialog(deleting.map { "Delete “\($0.name)”?" } ?? "", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button("Delete app", role: .destructive) { if let p = deleting { model.delete(p) }; deleting = nil }
            Button("Cancel", role: .cancel) { deleting = nil }
        } message: {
            Text("Its chats, roadmap and Canvas are removed from Rocket. The app's own GitHub repository is archived, not deleted, so the code is never lost.")
        }
    }

    /// Search and New, in one glass pill (top right).
    private var trailing: some View {
        HStack(spacing: 0) {
            Button { searching = true } label: {
                Image(systemName: "magnifyingglass").frame(width: 46, height: 46).contentShape(Rectangle())
            }
            .accessibilityLabel("Find an app")
            Menu {
                Button(action: newApp) { Label("New app", systemImage: "square.and.pencil") }
                Button { importing = true } label: { Label("Bring in a project", systemImage: "tray.and.arrow.down") }
            } label: {
                Image(systemName: "plus").frame(width: 46, height: 46).contentShape(Rectangle())
            }
            .accessibilityLabel("New app")
        }
        .font(.system(size: 17, weight: .semibold))
        .foregroundStyle(Color.primary)
        .buttonStyle(.plain)
        .padding(.horizontal, 4)
        .rocketGlass(Capsule())
    }

    @ViewBuilder
    private func menu(_ p: Project) -> some View {
        Button { path.append(p) } label: { Label("Open", systemImage: "arrow.up.right") }
        Button { model.togglePin(p) } label: { Label(p.pinned ? "Unpin" : "Pin", systemImage: p.pinned ? "pin.slash" : "pin") }
        Button { newName = p.name; renaming = p } label: { Label("Rename", systemImage: "pencil") }
        Button(role: .destructive) { deleting = p } label: { Label("Delete", systemImage: "trash") }
    }
}

/// One app in the grid: the top of its preview, its name and how it's doing.
struct AppCard: View {
    var project: Project
    var width: CGFloat
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        let running = model.buildComputer.isBuilding(project.slug)
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        VStack(alignment: .leading, spacing: 10) {
            SitePreview(project: project, width: width, radius: 24)
                .frame(width: width, height: width * 1.3, alignment: .top)
                .clipShape(shape)
                .overlay(shape.strokeBorder(t.hairline, lineWidth: 0.5))
                .overlay(alignment: .topTrailing) {
                    if running {
                        ProgressView().controlSize(.small)
                            .frame(width: 32, height: 32)
                            .background(Circle().fill(.regularMaterial))
                            .padding(8)
                    }
                }
                .shadow(color: .black.opacity(t.dark ? 0.45 : 0.1), radius: 16, y: 8)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    if project.pinned {
                        Image(systemName: "pin.fill").font(.system(size: 11, weight: .semibold)).foregroundStyle(t.secondary)
                    }
                    Text(project.name).tkFont(16, weight: .semibold).foregroundStyle(t.text).lineLimit(1)
                }
                Text(status(running)).tkFont(13).foregroundStyle(t.secondary).lineLimit(1)
            }
            .padding(.horizontal, 4)
        }
        .frame(width: width, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func status(_ running: Bool) -> String {
        if running { return buildPercent(project.slug, model).map { "Building · \($0)%" } ?? "Building…" }
        if model.published[project.slug] != nil { return "Live · edited \(shortAgo(project.updatedAt))" }
        return "Edited \(shortAgo(project.updatedAt))"
    }
}
