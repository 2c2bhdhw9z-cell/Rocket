import SwiftUI
import UniformTypeIdentifiers
import PhotosUI
import QuickLook
import RocketCore

/// Pinned: pictures, PDFs, links and notes about this app. The AI reads the ones it should keep in mind on every turn;
/// the rest only when it looks something up.
struct PinnedBoard: View {
    let project: Project
    var asked: () -> Void
    @Environment(AppModel.self) private var model
    @State private var search = ""
    @State private var addingNote = false
    @State private var addingLink = false
    @State private var importingFile = false
    @State private var photos: [PhotosPickerItem] = []
    @State private var showPhotos = false
    @State private var noteTitle = ""
    @State private var noteText = ""
    @State private var linkText = ""
    @State private var open: CanvasItem?
    @State private var showCamera = false
    @State private var asking: CanvasItem?
    @State private var question = ""
    @State private var confirmTidy = false
    @State private var renamingItem: CanvasItem?
    @State private var renameText = ""

    var body: some View {
        let canvas = model.canvases[project.slug] ?? RocketCore.Canvas()
        let items = canvas.search(search)
        VStack(alignment: .leading, spacing: 14) {
            if canvas.items.count > 6 { RKSearch(prompt: "Find something", text: $search) }
            if canvas.items.isEmpty { RKFootnote("Add pictures, PDFs, links and notes about this app. Rocket can look at them while it builds.") }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10, alignment: .top)], alignment: .leading, spacing: 10) {
                ForEach(items) { item in
                    Button { open = item } label: { PinnedCard(slug: project.slug, item: item) }
                        .buttonStyle(Press())
                        .contextMenu { itemMenu(item) }
                }
                adder(canvas.items.count)
            }
        }
        .task { await model.loadCanvas(project.slug) }
        .photosPicker(isPresented: $showPhotos, selection: $photos, maxSelectionCount: 20, matching: .any(of: [.images, .videos]))
        .onChange(of: photos) { _, items in
            guard !items.isEmpty else { return }
            Task {
                for (n, item) in items.enumerated() {
                    guard let data = try? await item.loadTransferable(type: Data.self) else { continue }
                    let ext = item.supportedContentTypes.first?.preferredFilenameExtension ?? "jpg"
                    let stamp = Date().formatted(date: .abbreviated, time: .standard).replacingOccurrences(of: ":", with: ".")
                    await model.addFile(project.slug, name: "Picture \(stamp)\(items.count > 1 ? " \(n + 1)" : "").\(ext)", data: data)
                }
                photos = []
            }
        }
        // Every file type, several at once (zip a folder in Files to add it).
        .filePicker(isPresented: $importingFile) { picked in
            let big = picked.filter { $0.data.count > 100 * 1024 * 1024 }
            if !big.isEmpty { model.problem = FriendlyError("\(big.map(\.name).joined(separator: ", ")) is over 100 MB, so it wasn't added.", action: "OK") }
            Task { for f in picked where f.data.count <= 100 * 1024 * 1024 { await model.addFile(project.slug, name: f.name, data: f.data) } }
        }
        .alert("New note", isPresented: $addingNote) {
            TextField("Title", text: $noteTitle)
            TextField("Note", text: $noteText, axis: .vertical)
            Button("Add") { model.addNote(project.slug, title: noteTitle, text: noteText); noteTitle = ""; noteText = "" }
            Button("Cancel", role: .cancel) { noteTitle = ""; noteText = "" }
        }
        .alert("Add a link", isPresented: $addingLink) {
            TextField("https://…", text: $linkText).keyboardType(.URL).textInputAutocapitalization(.never)
            Button("Add") { model.addLink(project.slug, url: linkText); linkText = "" }
            Button("Cancel", role: .cancel) { linkText = "" }
        }
        .sheet(item: $open) { item in CanvasItemSheet(slug: project.slug, item: item) }
        .alert("Rename", isPresented: Binding(get: { renamingItem != nil }, set: { if !$0 { renamingItem = nil } })) {
            TextField("Name", text: $renameText)
            Button("Save") { if let i = renamingItem { model.renameCanvasItem(project.slug, i, to: renameText) }; renamingItem = nil }
            Button("Cancel", role: .cancel) { renamingItem = nil }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { img in
                guard let d = img.jpegData(compressionQuality: 0.85) else { return }
                Task { await model.addFile(project.slug, name: "Photo \(Date().formatted(date: .abbreviated, time: .shortened)).jpg", data: d) }
            }
            .ignoresSafeArea()
        }
        .alert(asking.map { "Ask about “\($0.title)”" } ?? "", isPresented: Binding(get: { asking != nil }, set: { if !$0 { asking = nil } })) {
            TextField("What do you want to know?", text: $question)
            Button("Ask") {
                if let item = asking { send("About the pinned item “\(item.title)” (id \(item.id)): \(question)") }
                question = ""; asking = nil
            }
            Button("Cancel", role: .cancel) { question = ""; asking = nil }
        }
        .confirmationDialog("Tidy up what's pinned?", isPresented: $confirmTidy, titleVisibility: .visible) {
            Button("Tidy up") {
                send("Tidy up this project's Canvas (its pinned things): give unclear items clear titles, write a one-line summary where one is missing, and put related items in groups. Don't remove anything I added; list anything that looks out of date and ask me about it.")
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Rocket's AI renames, sums up and groups the items, and asks before removing anything you added. It costs a little fuel, like a chat message.")
        }
    }

    @ViewBuilder private func itemMenu(_ item: CanvasItem) -> some View {
        Button { model.toggleRemember(project.slug, item) } label: {
            Label(item.remember ? "Don't keep in mind" : "Keep in mind", ic: "thought")
        }
        Button { asking = item } label: { Label("Ask about this", ic: "chat") }
        if let u = item.url.flatMap(URL.init(string:)) { Link(destination: u) { Label("Open link", ic: "globe") } }
        Button { renameText = item.title; renamingItem = item } label: { Label("Rename", ic: "pencil") }
        Button { model.duplicateCanvasItem(project.slug, item) } label: { Label("Duplicate", ic: "copy") }
        if let u = item.url.flatMap(URL.init(string:)) { ShareLink(item: u) { Label("Share", ic: "share") } }
        else if let text = item.text, !text.isEmpty { ShareLink(item: text) { Label("Share", ic: "share") } }
        Button(role: .destructive) { model.removeCanvasItem(project.slug, item) } label: { Label("Remove", ic: "trash") }
    }

    private func send(_ text: String) {
        Task { await model.sendChat(text, slug: project.slug, milestoneId: nil) }
        asked()
    }

    /// The last tile adds something.
    private func adder(_ count: Int) -> some View {
        Menu {
            Button { showPhotos = true } label: { Label("Photos or videos", ic: "photo") }
            if UIImagePickerController.isSourceTypeAvailable(.camera) { Button { showCamera = true } label: { Label("Camera", ic: "camera") } }
            Button { importingFile = true } label: { Label("Files", ic: "folder") }
            Button { addingNote = true } label: { Label("Note", ic: "note") }
            Button { addingLink = true } label: { Label("Link", ic: "link") }
            Button { paste() } label: { Label("Paste", ic: "paste") }
            if count > 1 {
                Divider()
                Button { confirmTidy = true } label: { Label("Tidy up", ic: "skill") }
            }
        } label: {
            VStack(spacing: 8) { Image(ic: "plus").icon(28); Text("Add").tkFont(15.5, weight: .medium) }
                .foregroundStyle(Color.soft)
                .frame(maxWidth: .infinity, minHeight: 162)
                .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.line, lineWidth: 1))
                .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .menuOrder(.fixed)
        .buttonStyle(.plain)
        .accessibilityLabel("Pin something")
    }

    /// Paste a picture, a link or text from the clipboard.
    private func paste() {
        let pb = UIPasteboard.general
        if let img = pb.image, let d = img.jpegData(compressionQuality: 0.85) {
            Task { await model.addFile(project.slug, name: "Pasted \(Date().formatted(date: .abbreviated, time: .shortened)).jpg", data: d) }
        } else if let u = pb.url, u.scheme == "https" || u.scheme == "http" {
            model.addLink(project.slug, url: u.absoluteString)
        } else if let t = pb.string?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty {
            if let u = URL(string: t), u.scheme == "https", !t.contains(" ") { model.addLink(project.slug, url: t) }
            else { model.addNote(project.slug, title: "", text: t) }
        } else {
            model.problem = FriendlyError("There's nothing on the clipboard to paste.", action: "OK")
        }
    }
}

/// One pinned thing: its picture (or an icon), its name and what it is.
struct PinnedCard: View {
    let slug: String
    let item: CanvasItem
    @Environment(AppModel.self) private var model
    @State private var thumb: UIImage?

    /// Pictures, PDFs and videos show the file itself.
    private var previewable: Bool { item.assetRef != nil && [.picture, .pdf, .video].contains(item.kind) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.raised
                .overlay {
                    if let thumb { Image(uiImage: thumb).resizable().scaledToFill() }
                    else { Image(ic: item.kind.symbol).icon(34).foregroundStyle(Color.soft) }
                }
                .frame(height: 104).clipped()
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title).tkFont(15.5, weight: .semibold).foregroundStyle(Color.ink).lineLimit(1)
                HStack(spacing: 5) {
                    Text(kind).lineLimit(1)
                    if item.remember { Image(ic: "thought").icon(16).accessibilityLabel("Kept in mind") }
                }
                .tkFont(14).foregroundStyle(Color.soft)
            }
            .padding(.horizontal, 14).padding(.top, 11).padding(.bottom, 13)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .task(id: item.assetRef) {
            guard previewable else { return }
            thumb = await model.canvasThumbnail(slug, item)
        }
    }

    private var kind: String { item.kind == .link ? URL(string: item.url ?? "")?.host() ?? "Link" : item.kindName }
}

extension CanvasItem {
    /// What it is, in a word.
    var kindName: String {
        switch kind {
        case .note: return "Note"
        case .projectNotes: return "Rocket's notes"
        case .link: return "Link"
        case .pdf: return "PDF"
        case .picture: return "Picture"
        case .video: return "Video"
        case .ipa: return "iPhone app"
        case .apk: return "Android app"
        case .zip: return "ZIP"
        case .file:
            let ext = (title as NSString).pathExtension
            return ext.isEmpty ? "File" : ext.uppercased()
        }
    }
}

struct CanvasItemSheet: View {
    let slug: String
    let item: CanvasItem
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var picture: UIImage?
    @State private var preview: URL?
    @State private var loading = false
    @State private var problem: String?

    var body: some View {
        RKForm {
            if let picture {
                Button { Task { await open() } } label: {
                    Image(uiImage: picture).resizable().scaledToFit().frame(maxWidth: .infinity).clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                }
                .buttonStyle(.plain).accessibilityLabel("Open \(item.title)")
            }
            if let problem { QuietNote(text: problem).padding(.horizontal, 8) }
            if let t = item.text, !t.isEmpty { RKSection { Text(t).textSelection(.enabled) } }
            RKSection {
                if item.assetRef != nil { Button(loading ? "Opening…" : "Open it") { Task { await open() } }.disabled(loading) }
                if let u = item.url.flatMap(URL.init(string:)) { Link(destination: u) { Text(u.absoluteString).lineLimit(1).truncationMode(.middle).frame(maxWidth: .infinity, alignment: .leading) } }
                LabeledContent("What it is", value: item.kindName)
                if let s = item.size { LabeledContent("Size", value: ByteCountFormatter.string(fromByteCount: Int64(s), countStyle: .file)) }
                LabeledContent("Added", value: item.updatedAt.formatted(date: .abbreviated, time: .shortened))
            }
            RKSection {
                Toggle("Keep in mind", isOn: Binding(get: { model.canvases[slug]?.items.first { $0.id == item.id }?.remember ?? item.remember },
                                                      set: { _ in model.toggleRemember(slug, item) }))
            } footer: { Text("Rocket reads it with every message about this app.") }
            if let s = item.summary { RKSection("What Rocket noted") { Text(s).tkFont(16) } }
            RKSection { Button("Remove", role: .destructive) { model.removeCanvasItem(slug, item); dismiss() } }
        }
        .pageHeader(item.title)
        .tkSheet()
        .quickLookPreview($preview)
        .task {
            guard item.kind == .picture, item.assetRef != nil, !model.demo else { return }
            if let u = try? await model.canvasFileURL(slug, item), let d = try? Data(contentsOf: u) { picture = UIImage(data: d) }
        }
        .presentationDetents([.medium, .large])
    }

    private func open() async {
        loading = true; problem = nil
        defer { loading = false }
        do { preview = try await model.canvasFileURL(slug, item) }
        catch let f as FriendlyError { problem = f.message } catch { problem = error.localizedDescription }
    }
}
