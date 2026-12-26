import SwiftUI
import PhotosUI
import QuickLook
import UniformTypeIdentifiers
import RocketCore

/// A photo waiting to go with the next message.
struct Attachment: Identifiable, Equatable {
    let id = UUID()
    var jpeg: Data
    var thumb: UIImage
    /// Any other file (a zip, an ipa, a PDF, text…), sent as it is.
    var file: PickedFile? = nil
}

extension Array where Element == Attachment {
    var photos: [Data] { filter { $0.file == nil }.map(\.jpeg) }
    var files: [PickedFile] { compactMap(\.file) }
}

/// The message box: + | words | mic | send. It grows when you write: the words get the full width on top.
struct Composer: View {
    @Binding var draft: String
    @Binding var attachments: [Attachment]
    var placeholder: String
    var canSend: Bool
    /// The project this chat is in, so its thinking level is remembered with it (nil for a new app).
    var slug: String? = nil
    /// Words only: no + in front (what they're about is already on the screen).
    var plain = false
    /// There's something to send without words (a drawing).
    var ready = false
    /// Something is being made or saved: Send shows a spinner.
    var working = false
    /// A run is going and the box is empty: Send turns into Stop.
    var stop: (() -> Void)? = nil
    /// "Bring in a project" (a new app only).
    var bringIn: (() -> Void)? = nil
    var typing: Binding<Bool>? = nil
    var send: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @State private var pickingPhotos = false
    @State private var pickingFiles = false
    @State private var tooBig = false
    @State private var camera = false
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var choosingModel = ["workspace-models", "workspace-effort", "workspace-model-menu"].contains(LaunchOptions.screen ?? "")
    @State private var dictation = Dictation()
    @State private var marking: Attachment?
    /// Tapping a file before sending opens it (Quick Look).
    @State private var previewing: URL?
    @FocusState private var focused: Bool

    private var tall: Bool { focused || !draft.isEmpty || !attachments.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !attachments.isEmpty { waiting }
            ComposerLayout(tall: tall, left: plain ? 18 : 48) {
                if plain { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) } else { add }
                TextField(placeholder, text: $draft, axis: .vertical)
                    .tkFont(17).foregroundStyle(Color.ink)
                    .lineLimit(1...6)
                    .focused($focused)
                    .tint(appearance.highlight)
                    .accessibilityIdentifier("chatField")
                mic
                go
            }
            if let problem = dictation.problem {
                Text(problem).tkFont(14).foregroundStyle(Color.need).padding(.horizontal, 18).padding(.bottom, 14)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .onTapGesture { focused = true }
        .rocketGlass(RoundedRectangle(cornerRadius: 28, style: .continuous), interactive: false)
        .animation(.spring(response: 0.32, dampingFraction: 0.86), value: tall)
        .onChange(of: focused) { _, on in typing?.wrappedValue = on }
        .photosPicker(isPresented: $pickingPhotos, selection: $photoItems, maxSelectionCount: 6, selectionBehavior: .ordered, matching: .images)
        .onChange(of: photoItems) { _, items in
            guard !items.isEmpty else { return }
            Task {
                for item in items {
                    if let d = try? await item.loadTransferable(type: Data.self) { add(d) }
                }
                photoItems = []
            }
        }
        .filePicker(isPresented: $pickingFiles) { picked in
            for f in picked {
                if f.isPicture, UIImage(data: f.data) != nil { add(f.data) } else { addFile(f) }
            }
        }
        .fullScreenCover(isPresented: $camera) {
            CameraPicker { img in if let d = img.jpegData(compressionQuality: 0.85) { add(d) } }.ignoresSafeArea()
        }
        .shortSheet(isPresented: $choosingModel) { ModelSheet(slug: slug) }
        .quickLookPreview($previewing)
        .alert("That's too much to send at once", isPresented: $tooBig) { Button("OK", role: .cancel) {} } message: {
            Text("Send up to 10 files, 40 MB in all, in one message.")
        }
        .fullScreenCover(item: $marking) { a in
            MarkupSheet(image: UIImage(data: a.jpeg) ?? a.thumb) { drawn in
                guard let i = attachments.firstIndex(where: { $0.id == a.id }), let jpeg = drawn.jpegData(compressionQuality: 0.85) else { return }
                attachments[i] = Composer.attachment(jpeg: jpeg, image: drawn)
            }
        }
        .task {
            guard model.demo, LaunchOptions.screen == "workspace-markup" else { return }
            try? await Task.sleep(for: .seconds(0.6))
            marking = attachments.first
        }
        .task { if model.buildComputer.models.isEmpty, !model.demo { await model.buildComputer.loadModels(model) } }
        .onDisappear { dictation.stop() }
    }

    // MARK: Its parts

    private var add: some View {
        Menu {
            Button { pickingPhotos = true } label: { Label("Photos", ic: "photo") }
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button { camera = true } label: { Label("Camera", ic: "camera") }
            }
            Button { pickingFiles = true } label: { Label("Files", ic: "folder") }
            Button { model.connectorsOpen = true } label: { Label("Connectors", ic: "plug") }
            if let bringIn { Button(action: bringIn) { Label("Bring in a project", ic: "zip") } }
            Divider()
            Button { choosingModel = true } label: {
                Image(ic: "model")
                Text(modelTitle)
                if let effort { Text(effort) }
            }
            .accessibilityIdentifier("modelPill")
            Toggle(isOn: Binding(get: { model.planMode[planKey] == true }, set: { model.setPlanMode($0, for: planKey) })) {
                Label("Plan first", ic: "plan")
            }
            .accessibilityIdentifier("planModeToggle")
        } label: {
            Image(ic: "plus").icon(24).foregroundStyle(Color.ink).frame(width: 48, height: 56).contentShape(Rectangle())
        }
        .menuOrder(.fixed)
        .buttonStyle(.plain)
        .accessibilityLabel("Add photos or files, pick the AI model")
    }

    private var mic: some View {
        Button { dictation.toggle(into: $draft) } label: {
            Image(ic: dictation.listening ? "wave" : "mic").icon(24)
                .foregroundStyle(dictation.listening ? appearance.highlight : Color.ink)
                .symbolEffect(.pulse, isActive: dictation.listening)
                .frame(width: 42, height: 56).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(dictation.listening ? "Stop dictating" : "Speak")
    }

    private var go: some View {
        let stops = stop != nil && !hasWords
        let on = stops || sendEnabled
        return Button { if stops { stop?() } else { send() } } label: {
            ZStack {
                if working { ProgressView().tint(Color.onInk) }
                else { Image(ic: stops ? "stop" : "send").icon(22).fontWeight(.semibold).contentTransition(.symbolEffect(.replace)) }
            }
            .foregroundStyle(on || working ? Color.onInk : Color.faint)
            .frame(width: 42, height: 42)
            .background(Circle().fill(on || working ? Color.ink : Color.ink.opacity(0.12)))
            .frame(width: 52, height: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(Press())
        .disabled(!on)
        .animation(.easeOut(duration: 0.2), value: on)
        .accessibilityLabel(stops ? "Stop" : "Send")
    }

    /// Photos and files going with the next message.
    private var waiting: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(attachments) { a in
                    Button { if let f = a.file { previewing = Self.previewFile(f) } else { marking = a } } label: {
                        if let f = a.file {
                            VStack(spacing: 4) {
                                Image(ic: "page").icon(24).foregroundStyle(Color.soft)
                                Text(f.name).tkFont(12).foregroundStyle(Color.ink).lineLimit(1).truncationMode(.middle)
                            }
                            .padding(6).frame(width: 96, height: 64)
                            .background(Color.ink.opacity(0.08))
                        } else {
                            Image(uiImage: a.thumb).resizable().scaledToFill().frame(width: 64, height: 64)
                        }
                    }
                    .buttonStyle(.plain)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .accessibilityLabel(a.file.map { "Preview \($0.name)" } ?? "Draw on this photo")
                    .overlay(alignment: .topTrailing) {
                        Button { withAnimation(.snappy) { attachments.removeAll { $0.id == a.id } } } label: {
                            Image(ic: "close").icon(13).foregroundStyle(.white)
                                .frame(width: 22, height: 22).background(Circle().fill(.black.opacity(0.65)))
                                .frame(width: 32, height: 32, alignment: .topTrailing).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).padding(4)
                        .accessibilityLabel(a.file.map { "Remove \($0.name)" } ?? "Remove photo")
                    }
                }
            }
            .padding(.horizontal, 14)
        }
        .scrollIndicators(.hidden)
        .padding(.top, 14)
    }

    private var planKey: String { slug ?? AppModel.newAppKey }

    private var hasWords: Bool { ready || !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !attachments.isEmpty }
    private var sendEnabled: Bool { canSend && hasWords }

    private var modelTitle: String {
        guard let id = model.settings.builderModel else { return "Pick an AI model" }
        return ModelName.pretty(Thinking.base(id))
    }

    /// How hard it thinks, when this model can be told.
    private var effort: String? {
        guard let id = model.settings.builderModel else { return nil }
        let choices = Thinking.choices(for: id, catalog: model.buildComputer.models.map(\.id), listed: model.buildComputer.models.effortTable)
        return (model.thinking(slug)?.label ?? choices.first?.label).map { "Thinks: \($0.lowercased())" }
    }

    /// A picked file written to a temporary folder so Quick Look can show it.
    static func previewFile(_ f: PickedFile) -> URL? {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("preview-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(f.name.isEmpty ? "file" : (f.name as NSString).lastPathComponent)
        return (try? f.data.write(to: url)) != nil ? url : nil
    }

    /// Photos go out as JPEGs no wider than 1600 px, at most six.
    private func add(_ data: Data) {
        guard attachments.count < 6, let img = UIImage(data: data) else { return }
        let scale = min(1, 1600 / max(img.size.width, img.size.height))
        let size = CGSize(width: img.size.width * scale, height: img.size.height * scale)
        let resized = UIGraphicsImageRenderer(size: size).image { _ in img.draw(in: CGRect(origin: .zero, size: size)) }
        guard let jpeg = resized.jpegData(compressionQuality: 0.8) else { return }
        withAnimation(.snappy) { attachments.append(Composer.attachment(jpeg: jpeg, image: resized)) }
    }

    /// Files go as they are, up to 40 MB in all (the build computer saves them next to the project).
    private func addFile(_ f: PickedFile) {
        let total = attachments.files.reduce(0) { $0 + $1.data.count } + f.data.count
        guard attachments.count < 10, total <= 40_000_000 else { tooBig = true; return }
        withAnimation(.snappy) { attachments.append(Attachment(jpeg: Data(), thumb: UIImage(), file: f)) }
    }

    static func attachment(jpeg: Data, image: UIImage) -> Attachment {
        let w = max(image.size.width, 1)
        let thumb = UIGraphicsImageRenderer(size: CGSize(width: 120, height: 120 * image.size.height / w))
            .image { c in image.draw(in: CGRect(origin: .zero, size: c.format.bounds.size)) }
        return Attachment(jpeg: jpeg, thumb: thumb)
    }
}

/// The message box's four parts. One row when it's empty; with words in it they get the full width and the buttons
/// a row of their own. A layout, not two views, so the keyboard stays up while it changes.
private struct ComposerLayout: Layout {
    var tall: Bool
    var left: CGFloat = 48
    private let row: CGFloat = 56, mic: CGFloat = 42, send: CGFloat = 52, side: CGFloat = 18

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = proposal.width ?? 360
        guard tall else { return CGSize(width: w, height: max(row, text(subviews, w - left - mic - send).height + 24)) }
        return CGSize(width: w, height: 16 + text(subviews, w - side * 2).height + row)
    }

    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let bottom = b.maxY - row / 2
        subviews[0].place(at: CGPoint(x: b.minX + left / 2, y: bottom), anchor: .center, proposal: .unspecified)
        subviews[2].place(at: CGPoint(x: b.maxX - send - mic / 2, y: bottom), anchor: .center, proposal: .unspecified)
        subviews[3].place(at: CGPoint(x: b.maxX - send / 2, y: bottom), anchor: .center, proposal: .unspecified)
        if tall {
            let w = b.width - side * 2
            subviews[1].place(at: CGPoint(x: b.minX + side, y: b.minY + 16), anchor: .topLeading, proposal: ProposedViewSize(width: w, height: nil))
        } else {
            subviews[1].place(at: CGPoint(x: b.minX + left, y: b.midY), anchor: .leading, proposal: ProposedViewSize(width: b.width - left - mic - send, height: nil))
        }
    }

    private func text(_ subviews: Subviews, _ w: CGFloat) -> CGSize { subviews[1].sizeThatFits(ProposedViewSize(width: w, height: nil)) }
}

/// The camera, for one photo.
struct CameraPicker: UIViewControllerRepresentable {
    var picked: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let c = UIImagePickerController()
        c.sourceType = .camera
        c.delegate = context.coordinator
        return c
    }
    func updateUIViewController(_ c: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ p: CameraPicker) { parent = p }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let img = info[.originalImage] as? UIImage { parent.picked(img) }
            parent.dismiss()
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}
