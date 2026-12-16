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

/// The chat bar, kept minimal: attachments above the field; + | text | model | send.
struct Composer: View {
    @Binding var draft: String
    @Binding var attachments: [Attachment]
    var placeholder: String
    var canSend: Bool
    /// 0...1 of the selected model's context window used by this chat (the context meter).
    var memory: Double? = nil
    /// The project this chat is in, so its thinking level is remembered with it (nil on New chat).
    var slug: String? = nil
    var send: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme
    @State private var pickingPhotos = false
    @State private var pickingFiles = false
    @State private var tooBig = false
    @State private var camera = false
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var choosingModel = ["workspace-models", "workspace-effort"].contains(LaunchOptions.screen ?? "")
    @State private var modelMenu = false
    @State private var effortMenu = false
    @State private var dictation = Dictation()
    @State private var marking: Attachment?
    /// Tapping a file before sending opens it (Quick Look).
    @State private var previewing: URL?
    @State private var showUsage = ["workspace-context", "workspace-context-detail"].contains(LaunchOptions.screen ?? "")

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        VStack(alignment: .leading, spacing: 10) {
            if !attachments.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(attachments) { a in
                            if let f = a.file {
                                Button { previewing = Self.previewFile(f) } label: {
                                    VStack(spacing: 4) {
                                        Image(systemName: "doc").font(.system(size: 18, weight: .regular)).foregroundStyle(t.secondary)
                                        Text(f.name).tkFont(10).foregroundStyle(t.text).lineLimit(2).multilineTextAlignment(.center)
                                    }
                                    .padding(6).frame(width: 84, height: 60)
                                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(t.raised))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Preview \(f.name)")
                                .overlay(alignment: .topTrailing) {
                                    Button { withAnimation(.snappy) { attachments.removeAll { $0.id == a.id } } } label: {
                                        Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                                            .frame(width: 22, height: 22).background(Circle().fill(.black.opacity(0.7)))
                                    }
                                    .buttonStyle(.plain).padding(3)
                                    .accessibilityLabel("Remove \(f.name)")
                                }
                            } else {
                            Button { marking = a } label: {
                                Image(uiImage: a.thumb).resizable().scaledToFill()
                                    .frame(width: 60, height: 60)
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    .overlay(alignment: .bottomLeading) {
                                        Image(systemName: "pencil.tip").font(.system(size: 9, weight: .bold)).foregroundStyle(.white)
                                            .frame(width: 18, height: 18).background(Circle().fill(.black.opacity(0.6))).padding(4)
                                    }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Draw on this photo")
                                .overlay(alignment: .topTrailing) {
                                    Button { withAnimation(.snappy) { attachments.removeAll { $0.id == a.id } } } label: {
                                        Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                                            .frame(width: 22, height: 22).background(Circle().fill(.black.opacity(0.7)))
                                    }
                                    .buttonStyle(.plain).padding(3)
                                    .accessibilityLabel("Remove photo")
                                }
                            }
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
            HStack(alignment: .bottom, spacing: 8) {
                TextField(placeholder, text: $draft, axis: .vertical)
                    .tkFont(17)
                    .lineLimit(1...6)
                    .tint(appearance.accentColor)
                    .accessibilityIdentifier("chatField")
                    .padding(.leading, 6)
                Button { dictation.toggle(into: $draft) } label: {
                    Image(systemName: dictation.listening ? "waveform" : "mic")
                        .font(.system(size: 18, weight: .regular))
                        .symbolEffect(.variableColor.iterative, isActive: dictation.listening)
                        .foregroundStyle(dictation.listening ? t.text : t.secondary)
                        .frame(width: 32, height: 28)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(dictation.listening ? "Stop dictating" : "Dictate")
            }
            if let problem = dictation.problem {
                Text(problem).tkFont(12).foregroundStyle(.orange).padding(.leading, 6)
            }
            HStack(spacing: 8) {
                Menu {
                    Button { pickingPhotos = true } label: { Label("Photos", systemImage: "photo.on.rectangle") }
                    Button { pickingFiles = true } label: { Label("Files", systemImage: "folder") }
                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        Button { camera = true } label: { Label("Camera", systemImage: "camera") }
                    }
                } label: {
                    Image(systemName: "plus").font(.system(size: 17, weight: .medium)).foregroundStyle(t.text)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(t.text.opacity(0.07)))
                        .overlay(Circle().strokeBorder(t.text.opacity(0.08), lineWidth: 0.5))
                }
                .accessibilityLabel("Add photos or files")
                Spacer(minLength: 4)
                if let memory, let slug {
                    Button { showUsage = true } label: {
                        HStack(spacing: 4) {
                            ContextRing(fraction: memory, size: 16)
                            Text("\(shownPercent(memory))%").tkFont(12, weight: .medium).monospacedDigit()
                        }
                        .foregroundStyle(memory >= ChatContext.warnAt ? Color.orange : t.secondary)
                        .padding(.horizontal, 4).frame(height: 36)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Context \(shownPercent(memory)) percent full, Plan Mode and fuel")
                    .accessibilityIdentifier("contextMeter")
                    .popover(isPresented: $showUsage, arrowEdge: .bottom) {
                        UsagePopover(slug: slug)
                            .presentationCompactAdaptation(.popover)
                    }
                }
                // Just the model's picture; its name is in the menu it opens.
                Button { modelMenu = true } label: {
                    modelPicture
                    .foregroundStyle(t.text)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(t.text.opacity(0.07)))
                    .overlay(Circle().strokeBorder(t.text.opacity(0.08), lineWidth: 0.5))
                    .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("AI model: \(modelTitle)")
                .accessibilityIdentifier("modelPill")
                .popover(isPresented: $modelMenu, attachmentAnchor: .rect(.bounds), arrowEdge: .bottom) {
                    ModelMenu(slug: slug)
                        .presentationCompactAdaptation(.popover)
                }
                if !thinkingChoices.isEmpty {
                    Button { effortMenu = true } label: {
                        HStack(spacing: 4) {
                            EffortRocket(power: ThinkingChoice.power(of: effortTitle, in: thinkingChoices), size: 12)
                            Text(effortTitle).lineLimit(1)
                            Image(systemName: "chevron.down").tkFont(10, weight: .bold).foregroundStyle(t.secondary)
                        }
                        .tkFont(14, weight: .medium).foregroundStyle(t.text)
                        .padding(.leading, 6).padding(.trailing, 12).frame(height: 36)
                        .background(Capsule().fill(t.text.opacity(0.07)))
                        .overlay(Capsule().strokeBorder(t.text.opacity(0.08), lineWidth: 0.5))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Effort: \(effortTitle)")
                    .accessibilityIdentifier("effortPill")
                    .popover(isPresented: $effortMenu, attachmentAnchor: .rect(.bounds), arrowEdge: .bottom) {
                        EffortMenu(slug: slug)
                            .presentationCompactAdaptation(.popover)
                    }
                }
                Button(action: send) {
                    Image(systemName: "arrow.up").font(.system(size: 17, weight: .bold))
                        .foregroundStyle(sendEnabled ? (t.dark ? Color.black : Color.white) : t.text.opacity(0.35))
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(sendEnabled ? t.text : t.text.opacity(0.08)))
                }
                .buttonStyle(.plain)
                .disabled(!sendEnabled)
                .accessibilityLabel("Send")
            }
        }
        .padding(.horizontal, 12).padding(.top, 15).padding(.bottom, 10)
        .rocketGlass(RoundedRectangle(cornerRadius: 30, style: .continuous), interactive: false)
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
        .sheet(isPresented: $choosingModel) { ModelPickerSheet(slug: slug) }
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
        .task {
            // The screenshot of the open model menu (the chat's own composer only).
            guard model.demo, LaunchOptions.screen == "workspace-model-menu", slug != nil else { return }
            try? await Task.sleep(for: .seconds(0.8))
            modelMenu = true
        }
        .onDisappear { dictation.stop() }
    }

    /// A picked file written to a temporary folder so Quick Look can show it.
    static func previewFile(_ f: PickedFile) -> URL? {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("preview-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(f.name.isEmpty ? "file" : (f.name as NSString).lastPathComponent)
        return (try? f.data.write(to: url)) != nil ? url : nil
    }

    /// The shared context percentage (same as the usage menu and the Context Window panel).
    private func shownPercent(_ memory: Double) -> Int {
        if let slug { return model.contextPercent(slug) }
        return Int((memory * 100).rounded())
    }

    /// The chosen model's maker logo (the whole model pill).
    @ViewBuilder private var modelPicture: some View {
        if let id = model.settings.builderModel {
            let owner = model.buildComputer.models.first { $0.id == id }?.ownedBy
            ProviderLogo(maker: ModelName.maker(id, ownedBy: owner), size: 20)
        } else {
            Image(systemName: "cpu").font(.system(size: 17, weight: .medium))
        }
    }

    /// The model's name, for VoiceOver (the pill itself shows only its picture).
    private var modelTitle: String {
        guard let id = model.settings.builderModel else { return "Choose model" }
        return ModelName.pretty(Thinking.base(id))
    }

    /// The effort (thinking level) choices for the current model; empty means no control.
    private var thinkingChoices: [ThinkingChoice] {
        guard let id = model.settings.builderModel else { return [] }
        return Thinking.choices(for: id, catalog: model.buildComputer.models.map(\.id), listed: model.buildComputer.models.effortTable)
    }

    private var effortTitle: String {
        model.thinking(slug)?.label ?? thinkingChoices.first?.label ?? "Effort"
    }

    private var sendEnabled: Bool {
        canSend && (!draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !attachments.isEmpty)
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

/// The effort (thinking level) choices for the current model, in a small popover that opens from the pill
/// next to the model's picture. The levels go up, highest at the top, each with its rocket taking off.
struct EffortMenu: View {
    var slug: String? = nil
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        let thinking = model.settings.builderModel.map { Thinking.choices(for: $0, catalog: model.buildComputer.models.map(\.id), listed: model.buildComputer.models.effortTable) } ?? []
        let chosen = model.thinking(slug)?.label
        VStack(alignment: .leading, spacing: 2) {
            Text(thinking.contains { $0.effort != nil } ? "Effort" : "Thinking")
                .tkFont(13, weight: .semibold).foregroundStyle(t.secondary).padding(.horizontal, 12).padding(.bottom, 2)
            ForEach(Array(thinking.reversed()), id: \.label) { c in
                let on = c.label == chosen
                Button {
                    model.setThinking(c.label, for: slug)
                    dismiss()
                } label: {
                    HStack(spacing: 10) {
                        EffortRocket(power: ThinkingChoice.power(of: c.label, in: thinking), size: 19)
                        Text(c.label).tkFont(16, weight: on ? .semibold : .medium)
                            .foregroundStyle(on ? t.text : t.text.opacity(0.75))
                            .lineLimit(1).minimumScaleFactor(0.8)
                        Spacer(minLength: 8)
                        if on { Image(systemName: "checkmark").font(.system(size: 14, weight: .semibold)).foregroundStyle(t.text) }
                    }
                    .padding(.horizontal, 10)
                    .frame(minHeight: 50)
                    .background {
                        if on { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(t.text.opacity(0.12)) }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(c.label)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .accessibilityIdentifier("effortPicker")
        .padding(.vertical, 12).padding(.horizontal, 8)
        .frame(width: 210)
    }
}

/// The AI model list: friendly names, grouped by who makes them, with search.
struct ModelPickerSheet: View {
    var slug: String? = nil
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        let listed = Set(Thinking.listed(model.buildComputer.models.map(\.id)))
        let all = model.buildComputer.models.filter { $0.supportsTools != false && listed.contains($0.id) }
        let current = model.settings.builderModel.map(Thinking.base)
        let thinking = model.settings.builderModel.map { Thinking.choices(for: $0, catalog: model.buildComputer.models.map(\.id), listed: model.buildComputer.models.effortTable) } ?? []
        let shown = all.filter { search.isEmpty || ModelName.pretty($0.id).localizedCaseInsensitiveContains(search) || $0.id.localizedCaseInsensitiveContains(search) }
        let sections = ModelName.grouped(shown)
        NavigationStack {
            List {
                if all.isEmpty {
                    if let why = model.buildComputer.modelsProblem {
                        Section {
                            Label(why, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange).tkFont(14)
                            Button("Try again") { Task { await model.buildComputer.loadModels(model) } }
                        }
                    } else if Keychain.has(.oneproviderKey) || model.demo {
                        HStack(spacing: 10) { ProgressView(); Text("Loading models…").foregroundStyle(t.secondary) }
                    } else {
                        Text("Add your AI key in Settings to see the models.").foregroundStyle(t.secondary)
                    }
                }
                if !thinking.isEmpty, search.isEmpty {
                    Section {
                        Picker("Thinking", selection: Binding(
                            get: { model.thinking(slug)?.label ?? thinking[0].label },
                            set: { model.setThinking($0, for: slug) })) {
                            ForEach(thinking, id: \.label) { Text($0.label).tag($0.label) }
                        }
                        .pickerStyle(.segmented)
                        .accessibilityIdentifier("thinkingPicker")
                    } header: {
                        Text("Thinking")
                    } footer: {
                        Text(thinking.contains { $0.effort != nil }
                             ? "Higher thinks longer before answering. It takes more time and costs more."
                             : "Thinking takes longer before answering and costs more.")
                    }
                }
                ForEach(sections) { section in
                    Section {
                        ForEach(section.models) { m in
                            Button { choose(m.id) } label: {
                                HStack(spacing: 12) {
                                    ProviderLogo(maker: section.maker, size: 20).foregroundStyle(t.text)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(ModelName.pretty(m.id)).tkFont(16).foregroundStyle(t.text)
                                        if let p = m.price { Text(priceLine(p)).tkFont(12).foregroundStyle(t.secondary) }
                                    }
                                    Spacer()
                                    if m.id == current {
                                        Image(systemName: "checkmark").tkFont(15, weight: .bold).foregroundStyle(appearance.accentColor)
                                    }
                                }
                                .frame(minHeight: 40)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    } header: {
                        HStack(spacing: 6) {
                            ProviderLogo(maker: section.maker, size: 13)
                            Text(section.maker)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .searchable(text: $search, prompt: "Search models")
            .navigationTitle("AI model")
            .tkOpaqueSheet()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .task { if all.isEmpty, !model.demo { await model.buildComputer.loadModels(model) } }
        }
        .presentationDetents([.medium, .large])
        .presentationCornerRadius(32)
    }

    private func priceLine(_ p: ModelPrice) -> String {
        let per = (p.input + p.output * 0.25)
        return per < 1 ? "Low cost" : per < 6 ? "Medium cost" : "High cost"
    }

    private func choose(_ id: String) {
        let base = Thinking.base(id)
        Task { await model.updateSettings("rocket: builder model") { $0.builderModel = base } }
        // Stay open when the new model has a thinking switch, so it can be set right away.
        if Thinking.choices(for: base, catalog: model.buildComputer.models.map(\.id), listed: model.buildComputer.models.effortTable).isEmpty { dismiss() }
    }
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
