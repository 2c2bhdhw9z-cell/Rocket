import SwiftUI
import UniformTypeIdentifiers
import PhotosUI
import QuickLook
import RocketCore

/// The Canvas (step 7): the project's board for files, pictures, links and notes. Items marked
/// "Remember" are read by the AI on every turn; the rest only when it looks something up.
struct CanvasTab: View {
    let project: Project
    /// Called after something is sent to the chat (Ask about this, Tidy up), to switch to it.
    var onAsked: () -> Void = {}
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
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
    /// Board (pan, zoom, move cards) or the list; the list stays the default.


    var body: some View {
        let canvas = model.canvases[project.slug] ?? RocketCore.Canvas()
        let items = canvas.search(search)
        ZStack(alignment: .bottomTrailing) {
            if canvas.items.isEmpty {
                DotGrid().ignoresSafeArea(edges: .bottom)
                EmptyStateCard(icon: "square.on.square.dashed", title: "Your Canvas is empty",
                               text: "Drop in pictures, PDFs, links and notes about this project. Tap + to add one; mark it Remember and the AI keeps it in mind.")
            } else {
                // One endless board: pan with a finger, pinch to zoom. No scrolling list.
                CanvasBoard(slug: project.slug, items: items, open: { open = $0 }) { item in itemMenu(item) }
                    .ignoresSafeArea(edges: .bottom)
                if canvas.items.count > 6 { searchField.frame(maxHeight: .infinity, alignment: .top) }
            }
            Menu {
                Button { addingNote = true } label: { Label("Note", systemImage: "note.text") }
                Button { addingLink = true } label: { Label("Link", systemImage: "link") }
                Button { showPhotos = true } label: { Label("Photos or videos", systemImage: "photo") }
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    Button { showCamera = true } label: { Label("Take a photo", systemImage: "camera") }
                }
                Button { importingFile = true } label: { Label("Files or folder", systemImage: "folder") }
                Button { paste() } label: { Label("Paste", systemImage: "doc.on.clipboard") }
                if canvas.items.count > 1 {
                    Divider()
                    Button { confirmTidy = true } label: { Label("Tidy up", systemImage: "wand.and.stars") }
                }
            } label: {
                Image(systemName: "plus").font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(appearance.onAccent)
                    .frame(width: 60, height: 60)
                    .background(appearance.accentGradient, in: Circle())
            }
            .padding(20)
            .accessibilityLabel("Add to Canvas")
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
        .sheet(isPresented: $importingFile) {
            // Every file type, several at once; a folder arrives as a .zip.
            DocumentPicker { picked in
                let big = picked.filter { $0.data.count > 100 * 1024 * 1024 }
                if !big.isEmpty { model.problem = FriendlyError("\(big.map(\.name).joined(separator: ", ")) is over 100 MB, so it wasn't added.", action: "OK") }
                Task { for f in picked where f.data.count <= 100 * 1024 * 1024 { await model.addFile(project.slug, name: f.name, data: f.data) } }
            }
            .ignoresSafeArea()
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
                if let item = asking { send("About the Canvas item “\(item.title)” (id \(item.id)): \(question)") }
                question = ""; asking = nil
            }
            Button("Cancel", role: .cancel) { question = ""; asking = nil }
        }
        .confirmationDialog("Tidy up the Canvas?", isPresented: $confirmTidy, titleVisibility: .visible) {
            Button("Tidy up") {
                send("Tidy up this project's Canvas: give unclear items clear titles, write a one-line summary where one is missing, and put related items in groups. Don't remove anything I added; list anything that looks out of date and ask me about it.")
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Rocket's AI renames, sums up and groups the items, and asks before removing anything you added. It costs a little fuel, like a chat message.")
        }
    }

    private var searchField: some View {
        HStack {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Search the Canvas", text: $search)
        }
        .fieldWell().padding(.horizontal, 16).padding(.top, 8)
    }

    @ViewBuilder private func itemMenu(_ item: CanvasItem) -> some View {
        Button { model.toggleRemember(project.slug, item) } label: {
            Label(item.remember ? "Stop remembering" : "Remember this", systemImage: item.remember ? "brain" : "brain.head.profile")
        }
        Button { asking = item } label: { Label("Ask about this", systemImage: "bubble.left") }
        if let u = item.url.flatMap(URL.init(string:)) { Link(destination: u) { Label("Open link", systemImage: "safari") } }
        Button { renameText = item.title; renamingItem = item } label: { Label("Rename", systemImage: "pencil") }
        Button { model.duplicateCanvasItem(project.slug, item) } label: { Label("Duplicate", systemImage: "plus.square.on.square") }
        if let u = item.url.flatMap(URL.init(string:)) { ShareLink(item: u) { Label("Share", systemImage: "square.and.arrow.up") } }
        else if let text = item.text, !text.isEmpty { ShareLink(item: text) { Label("Share", systemImage: "square.and.arrow.up") } }
        Button(role: .destructive) { model.removeCanvasItem(project.slug, item) } label: { Label("Remove", systemImage: "trash") }
    }

    private func send(_ text: String) {
        Task { await model.sendChat(text, slug: project.slug, milestoneId: nil) }
        onAsked()
    }

    /// Paste a picture, a link or text from the clipboard onto the Canvas.
    private func paste() {
        let pb = UIPasteboard.general
        if let img = pb.image, let d = img.jpegData(compressionQuality: 0.85) {
            Task { await model.addFile(project.slug, name: "Pasted \(Date().formatted(date: .abbreviated, time: .shortened)).jpg", data: d) }
        } else if let u = pb.url, u.scheme == "https" || u.scheme == "http" {
            model.addLink(project.slug, url: u.absoluteString)
        } else if let t = pb.string?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty {
            if let u = URL(string: t), u.scheme == "https", !t.contains(" ") { model.addLink(project.slug, url: t) }
            else { model.addNote(project.slug, title: String(t.split(separator: "\n").first ?? "Pasted").prefix(60).description, text: t) }
        } else {
            model.problem = FriendlyError("There's nothing on the clipboard to paste.", action: "OK")
        }
    }
}

struct CanvasCard: View {
    let slug: String
    let item: CanvasItem
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @State private var thumb: UIImage?

    /// Pictures, PDFs and videos show the file itself; everything else a small plain type label.
    private var previewable: Bool { item.assetRef != nil && [.picture, .pdf, .video].contains(item.kind) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if previewable {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.05))
                    if let thumb {
                        Image(uiImage: thumb).resizable().scaledToFill()
                            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity).clipped()
                    } else {
                        Image(systemName: item.kind.symbol).font(.system(size: 18, weight: .light)).foregroundStyle(.tertiary)
                    }
                }
                .frame(maxWidth: .infinity).frame(height: 78)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            HStack(spacing: 5) {
                if !previewable { Image(systemName: item.kind.symbol).font(.system(size: 11, weight: .medium)) }
                Text(typeLabel).font(.caption2.weight(.semibold)).textCase(.uppercase).kerning(0.4)
                Spacer(minLength: 0)
                if item.remember {
                    Image(systemName: "brain").font(.caption2.weight(.bold)).foregroundStyle(appearance.accentText)
                        .accessibilityLabel("Remembered")
                }
            }
            .foregroundStyle(.secondary)
            Text(item.title).font(.subheadline.weight(.semibold)).lineLimit(2)
            if !previewable {
                Text(item.summary ?? item.text ?? item.url ?? sizeText).font(.caption).foregroundStyle(.secondary).lineLimit(3)
            }
            Spacer(minLength: 0)
            HStack(spacing: 4) {
                Text(item.addedBy == .agent ? "Added by Rocket" : "Added by you").font(.caption2)
                if !item.versions.isEmpty { Text("· v\(item.versions.count + 1)").font(.caption2) }
            }
            .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
        .card(padding: 12, radius: 20)
        .task(id: item.assetRef) {
            guard previewable else { return }
            thumb = await model.canvasThumbnail(slug, item)
        }
    }

    private var typeLabel: String {
        switch item.kind {
        case .note: return "Note"
        case .projectNotes: return "Project notes"
        case .link: return URL(string: item.url ?? "")?.host() ?? "Link"
        case .pdf: return "PDF"
        case .picture: return "Picture"
        case .video: return "Video"
        case .ipa: return "iOS app"
        case .apk: return "Android app"
        case .zip: return "Zip"
        case .file:
            let ext = (item.title as NSString).pathExtension
            return ext.isEmpty ? "File" : ext
        }
    }

    private var sizeText: String {
        guard let s = item.size else { return item.kind.rawValue.capitalized }
        return ByteCountFormatter.string(fromByteCount: Int64(s), countStyle: .file)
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
        NavigationStack {
            List {
                if item.assetRef != nil {
                    Section {
                        if let picture {
                            Image(uiImage: picture).resizable().scaledToFit().frame(maxWidth: .infinity).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .onTapGesture { Task { await open() } }
                        }
                        Button { Task { await open() } } label: {
                            HStack { Label("Open \(item.title)", systemImage: "eye"); Spacer(); if loading { ProgressView() } }
                        }
                        .disabled(loading)
                        if let problem { Text(problem).tkFont(13).foregroundStyle(.orange) }
                    }
                }
                Section {
                    LabeledContent("Kind", value: item.kind.rawValue.replacingOccurrences(of: "_", with: " ").capitalized)
                    if let s = item.size { LabeledContent("Size", value: ByteCountFormatter.string(fromByteCount: Int64(s), countStyle: .file)) }
                    LabeledContent("Added", value: item.updatedAt.formatted(date: .abbreviated, time: .shortened))
                    if let u = item.url.flatMap(URL.init(string:)) { Link(destination: u) { Label(u.absoluteString, systemImage: "safari") } }
                }
                if let t = item.text, !t.isEmpty { Section("Note") { Text(t).textSelection(.enabled) } }
                if let s = item.summary { Section("What Rocket noted") { Text(s).font(.subheadline) } }
                Section {
                    Toggle(isOn: Binding(get: { model.canvases[slug]?.items.first { $0.id == item.id }?.remember ?? item.remember },
                                         set: { _ in model.toggleRemember(slug, item) })) {
                        Label("Remember this", systemImage: "brain")
                    }
                } footer: { Text("Remembered items are read by the AI on every turn in this project.") }
                Section {
                    Button("Remove from Canvas", role: .destructive) { model.removeCanvasItem(slug, item); dismiss() }
                }
            }
            .navigationTitle(item.title)
            .tkOpaqueSheet()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .quickLookPreview($preview)
            .task {
                guard item.kind == .picture, item.assetRef != nil, !model.demo else { return }
                if let u = try? await model.canvasFileURL(slug, item), let d = try? Data(contentsOf: u) { picture = UIImage(data: d) }
            }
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
