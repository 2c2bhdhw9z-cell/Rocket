import PhotosUI
import RocketCore
import SwiftUI
import UniformTypeIdentifiers

/// What's open from the Canvas, and where everything on it is on the screen, so a thing can grow out of its place and go
/// back to it.
@Observable
final class CanvasStage {
    private(set) var open: CanvasItem?
    /// The place it grew out of (the wall, the row of screens, a card in the chat). It stays empty while the thing is open.
    private(set) var from = ""
    private(set) var radius: CGFloat = 20
    @ObservationIgnored fileprivate var places: [String: CGRect] = [:]

    /// Where it is right now; nil when that isn't on the screen.
    var source: CGRect? { places[from] }

    func show(_ item: CanvasItem, from place: String, radius: CGFloat = 20) {
        self.radius = radius
        still { from = place; open = item }
    }

    func close() { still { open = nil; from = "" } }

    /// The cover it's on comes and goes without iOS's slide: only the thing itself moves.
    private func still(_ change: () -> Void) {
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t, change)
    }
}

extension View {
    /// Remembers where this is, and leaves its place empty while it's open.
    func canvasPlace(_ key: String, _ stage: CanvasStage?) -> some View {
        opacity(stage?.open != nil && stage?.from == key ? 0 : 1)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { stage?.places[key] = $0 }
            .onDisappear { stage?.places[key] = nil }
    }
}

/// The Canvas: the app's own screens, and everything the owner and Rocket put here to show how it should look and work.
/// It lays itself out (CanvasWall). Tap a thing to see it big, draw on it and say what to change.
struct CanvasTab: View {
    let project: Project
    var show: (WorkspaceTab) -> Void
    @Environment(AppModel.self) private var model
    @Environment(CanvasStage.self) private var stage
    @State private var pickingPhotos = false
    @State private var photos: [PhotosPickerItem] = []
    @State private var pickingFiles = false
    @State private var camera = false
    @State private var writing = LaunchOptions.screen == "canvas-write"
    /// What was just added, so the page moves to it.
    @State private var newest: String?

    private var slug: String { project.slug }
    /// There's an app to show, not only a plan for one.
    private var built: Bool {
        model.roadmap(for: slug).milestones.contains { $0.status == .done } || (model.threads[slug] ?? []).contains { $0.commitSha != nil }
    }

    var body: some View {
        let canvas = model.canvas(slug)
        ZStack {
            if canvas.items.isEmpty, !built { EmptyCanvas().transition(.opacity) } else { page(canvas).transition(.opacity) }
        }
        .animation(.smooth(duration: 0.3), value: canvas.items.isEmpty)
        .overlay(alignment: .bottomTrailing) { add.padding(.trailing, 14).padding(.bottom, 4) }
        .task {
            await model.loadCanvas(slug)
            await demo()
        }
        .task(id: model.bcReady) { if model.bcReady { await model.catchUpCanvas(slug) } }
        .photosPicker(isPresented: $pickingPhotos, selection: $photos, maxSelectionCount: 20, matching: .any(of: [.images, .videos]))
        .onChange(of: photos) { _, picked in
            guard !picked.isEmpty else { return }
            photos = []
            Task {
                for p in picked {
                    guard let data = try? await p.loadTransferable(type: Data.self) else { continue }
                    await model.addFile(slug, name: nil, type: p.supportedContentTypes.first, data: data)
                }
            }
        }
        // Every file type, several at once.
        .filePicker(isPresented: $pickingFiles) { picked in
            let limit = 100 * 1024 * 1024, big = picked.filter { $0.data.count > limit }
            if !big.isEmpty { model.problem = FriendlyError("\(big.map(\.name).joined(separator: ", ")) is over 100 MB, so it wasn't added.", action: "OK") }
            Task { for f in picked where f.data.count <= limit { await model.addFile(slug, name: f.name, data: f.data) } }
        }
        .fullScreenCover(isPresented: $camera) {
            CameraPicker { img in
                guard let d = img.jpegData(compressionQuality: 0.85) else { return }
                Task { await model.addFile(slug, name: nil, data: d) }
            }
            .ignoresSafeArea()
        }
        .shortSheet(isPresented: $writing) { NoteOrLinkSheet { newest = model.addWords(slug, $0) } }
        .onChange(of: model.canvasArriving[slug]?.last?.id) { _, id in if let id { newest = id } }
    }

    /// The pictures of every screen start with something open.
    private func demo() async {
        let opens = ["canvas-open": "Scoreboard", "canvas-draw": "League table", "canvas-note": "Season rules"]
        guard model.demo, let name = opens[LaunchOptions.screen ?? ""], let item = model.canvas(slug).items.first(where: { $0.name == name }) else { return }
        try? await Task.sleep(for: .seconds(0.8))
        stage.show(item, from: item.id, radius: item.section == .screen ? 25 : 20)
    }

    // MARK: The page

    private func page(_ canvas: RocketCore.Canvas) -> some View {
        let look = canvas.things(in: .look), work = canvas.things(in: .work)
        return ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    BigTitle("Canvas")
                    if let line = standing(canvas) {
                        Text(line).tkFont(17).lineSpacing(3).foregroundStyle(Color.soft)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 6).padding(.top, 8)
                    }
                    screens(canvas.things(in: .screen)).padding(.top, 20)
                    wall(.look, look)
                    wall(.work, work)
                    if look.isEmpty, work.isEmpty {
                        RKFootnote("Add pictures, links and notes that show how it should look and work.").padding(.top, 26)
                    }
                }
                .frame(maxWidth: 700).frame(maxWidth: .infinity)
                .padding(.horizontal, 14).padding(.top, 6).padding(.bottom, 88)
            }
            .scrollIndicators(.hidden)
            // The bar's own fade does this. iOS's would add a gray band over dark pictures in a light app.
            .scrollEdgeEffectHidden(true, for: .top)
            .refreshable { await model.loadCanvas(slug) }
            .onChange(of: newest) { _, id in
                guard let id else { return }
                withAnimation(.smooth(duration: 0.5)) { proxy.scrollTo(id, anchor: .center) }
            }
            .task {
                guard model.demo, LaunchOptions.screen == "workspace-canvas-board" else { return }
                try? await Task.sleep(for: .seconds(0.6))
                if let last = work.last { proxy.scrollTo(last.id, anchor: .bottom) }
            }
        }
    }

    /// What the app is, and how far along.
    private func standing(_ canvas: RocketCore.Canvas) -> String? {
        let line = [canvas.about, RocketCore.Canvas.standing(model.roadmap(for: slug))].compactMap { $0 }.joined(separator: " ")
        return line.isEmpty ? nil : line
    }

    @ViewBuilder private func screens(_ shots: [CanvasItem]) -> some View {
        let next = model.roadmap(for: slug).ordered.first { $0.status == .inProgress }
        let coming = shots.contains { $0.name.lowercased() == next?.title.lowercased() } ? nil : next
        if !shots.isEmpty || built || coming != nil {
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 10) {
                    ForEach(shots) { item in
                        Button { stage.show(item, from: item.id, radius: 25) } label: {
                            ScreenTile(name: item.name) { CanvasPicture(slug: slug, item: item) }.contentShape(Rectangle())
                        }
                        .buttonStyle(Press(scale: 0.97))
                        .accessibilityElement(children: .combine)
                        .contextMenu { ThingMenu(slug: slug, item: item) }
                        .canvasPlaceOfScreen(item.id, stage)
                        .id(item.id)
                    }
                    if shots.isEmpty, built {
                        Button { askForPictures() } label: {
                            ScreenTile(name: "Your app") {
                                VStack(spacing: 10) {
                                    Image(ic: "camera").icon(30).foregroundStyle(Color.ink)
                                    Text("Show my app here").tkFont(15, weight: .medium).foregroundStyle(Color.ink)
                                    Text("Rocket takes a picture of every screen.").tkFont(14).foregroundStyle(Color.soft)
                                }
                                .multilineTextAlignment(.center).padding(14)
                                .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.card)
                            }
                        }
                        .buttonStyle(Press(scale: 0.97))
                    }
                    if let coming {
                        Button { show(.plan) } label: {
                            ScreenTile(name: coming.title) {
                                PulseRing(pulse: model.buildComputer.runningJob[slug] == nil ? .next : .busy, size: 30)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.card)
                            }
                        }
                        .buttonStyle(Press(scale: 0.97))
                        .accessibilityLabel("\(coming.title), being built").accessibilityHint("Opens the plan")
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .contentMargins(.horizontal, 14, for: .scrollContent)
            .scrollIndicators(.hidden).scrollClipDisabled()
            .padding(.horizontal, -14)
        }
    }

    @ViewBuilder private func wall(_ section: CanvasSection, _ things: [CanvasItem]) -> some View {
        if !things.isEmpty {
            TKCaps(section.rawValue).padding(.top, 14)
            CanvasWallView(slug: slug, things: things).padding(.top, 10)
        }
    }

    private func askForPictures() {
        show(.chat)
        let ask = "Take a picture of every screen of my app and put them on the Canvas."
        if model.buildComputer.runningJob[slug] != nil { model.queueChat(slug, text: ask) }
        else { Task { await model.sendChat(ask, slug: slug, milestoneId: nil) } }
    }

    // MARK: Adding

    private var add: some View {
        Menu {
            Button { pickingPhotos = true } label: { Label("Photos", ic: "photo") }
            if UIImagePickerController.isSourceTypeAvailable(.camera) { Button { camera = true } label: { Label("Camera", ic: "camera") } }
            Button { pickingFiles = true } label: { Label("Files", ic: "folder") }
            Button { writing = true } label: { Label("Note or link", ic: "note") }
        } label: {
            HStack(spacing: 8) { Image(ic: "plus").icon(22); Text("Add").tkFont(17, weight: .semibold) }
                .foregroundStyle(Color.ink)
                .padding(.leading, 16).padding(.trailing, 22).frame(minHeight: 54)
                .contentShape(Capsule())
        }
        .menuOrder(.fixed)
        .buttonStyle(.plain)
        .rocketGlass(Capsule())
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityLabel("Add to the Canvas")
        .accessibilityIdentifier("canvasAdd")
    }
}

private let screenSize = CGSize(width: 158, height: 343.5)

/// One of the app's screens, the shape of a phone, with its name under it.
private struct ScreenTile<Inside: View>: View {
    var name: String
    @ViewBuilder var inside: () -> Inside

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 25, style: .continuous)
        VStack(spacing: 9) {
            inside().frame(width: screenSize.width, height: screenSize.height).clipShape(shape)
                .overlay(shape.strokeBorder(Color.ink.opacity(0.14), lineWidth: 0.5))
            Text(name).tkFont(15, weight: .medium).foregroundStyle(Color.ink).lineLimit(1).frame(width: screenSize.width)
        }
    }
}

private extension View {
    /// A screen's place is its picture, without the name under it.
    func canvasPlaceOfScreen(_ key: String, _ stage: CanvasStage) -> some View {
        opacity(stage.open != nil && stage.from == key ? 0 : 1)
            .onGeometryChange(for: CGRect.self) { let f = $0.frame(in: .global); return CGRect(x: f.minX, y: f.minY, width: f.width, height: screenSize.height) } action: { stage.places[key] = $0 }
            .onDisappear { stage.places[key] = nil }
    }
}

// MARK: The wall

/// Things in rows that fill the width, each in its own shape.
struct CanvasWallView: View {
    let slug: String
    let things: [CanvasItem]
    @Environment(AppModel.self) private var model
    @Environment(CanvasStage.self) private var stage
    @ScaledMetric(relativeTo: .body) private var noteSize: CGFloat = 16

    var body: some View {
        let shapes = things.map(shape)
        WallLayout(shapes: shapes, noteSize: min(noteSize, 32)) {
            ForEach(things) { item in
                Button { stage.show(item, from: item.id) } label: { WallTile(slug: slug, item: item) }
                    .buttonStyle(Press(scale: 0.97))
                    .contextMenu { ThingMenu(slug: slug, item: item) }
                    .canvasPlace(item.id, stage)
                    .id(item.id)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.5, dampingFraction: 0.82), value: things.map(\.id))
        .animation(.spring(response: 0.5, dampingFraction: 0.86), value: shapes)
    }

    private func shape(_ item: CanvasItem) -> CanvasWall.Shape {
        if item.isNote { return .note(WallTile.words(item)) }
        guard item.hasPicture else { return .plain }
        return .picture(item.assetRef.flatMap { model.canvasShapes[$0] } ?? (item.kind == .pdf ? 0.77 : item.kind == .link ? 1.7 : 1.2))
    }
}

/// Puts each thing where CanvasWall says, with the notes measured in the text size that's in use.
struct WallLayout: Layout {
    var shapes: [CanvasWall.Shape]
    var noteSize: CGFloat

    struct Cache { var width = -1.0; var size: CGFloat = 0; var shapes: [CanvasWall.Shape] = []; var places: [CGRect] = [] }
    func makeCache(subviews: Subviews) -> Cache { Cache() }

    private func places(_ width: CGFloat, _ cache: inout Cache) -> [CGRect] {
        if cache.width != width || cache.shapes != shapes || cache.size != noteSize {
            let size = noteSize
            cache = Cache(width: width, size: size, shapes: shapes, places: CanvasWall.places(shapes, width: width) { Self.tall($0, $1, size) })
        }
        return cache.places
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        let w = proposal.width ?? 360
        return CGSize(width: w, height: places(w, &cache).map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        for (s, r) in zip(subviews, places(b.width, &cache)) {
            s.place(at: CGPoint(x: b.minX + r.minX, y: b.minY + r.minY), proposal: ProposedViewSize(r.size))
        }
    }

    static let lineGap: CGFloat = 3
    /// How high a note is with these words, its padding included.
    static func tall(_ text: String, _ width: Double, _ size: CGFloat) -> Double {
        let gap = NSMutableParagraphStyle()
        gap.lineSpacing = lineGap
        let r = (text as NSString).boundingRect(with: CGSize(width: max(20, width - 32), height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading],
                                                attributes: [.font: UIFont.systemFont(ofSize: size), .paragraphStyle: gap], context: nil)
        return r.height.rounded(.up) + 32
    }
}

/// One thing on the wall: a picture, a note you can read, or a name.
struct WallTile: View {
    let slug: String
    let item: CanvasItem
    @Environment(AppModel.self) private var model

    /// The words on a note's tile; a long one is read when it's opened.
    static func words(_ item: CanvasItem) -> String { item.text.map { $0.isEmpty ? item.title : String($0.prefix(900)) } ?? item.title }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        let looking = model.canvasLooking.contains(item.id)
        inside
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.card)
            .overlay(alignment: .bottomLeading) {
                Group {
                    if looking { chip("Rocket is looking") { PulseRing(pulse: .busy, size: 14) } }
                    else if item.kind == .link, item.hasPicture { chip(item.site ?? item.name) { Image(ic: "globe").icon(16) } }
                    else if [.pdf, .video].contains(item.kind) { chip(item.name) { Image(ic: item.kind == .pdf ? "page" : "play").icon(16) } }
                }
                .padding(8).transition(.opacity)
            }
            .animation(.smooth(duration: 0.3), value: looking)
            .clipShape(shape)
            .overlay(shape.strokeBorder(Color.ink.opacity(0.14), lineWidth: 0.5))
            .contentShape(shape)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(item.isNote ? "Note: \(Self.words(item))" : "\(item.name), \(item.kindName)\(looking ? ", Rocket is looking" : "")")
            .accessibilityHint("Opens it to draw on or talk about")
    }

    @ViewBuilder private var inside: some View {
        if item.isNote {
            // The words fade out at the bottom only when there's more to read.
            ViewThatFits(in: .vertical) {
                noteText.frame(maxHeight: .infinity, alignment: .top)
                Color.clear.overlay(alignment: .top) { noteText.fixedSize(horizontal: false, vertical: true) }.clipped()
                    .mask(LinearGradient(stops: [.init(color: .black, location: 0.7), .init(color: .clear, location: 0.97)], startPoint: .top, endPoint: .bottom))
            }
        } else if item.hasPicture {
            CanvasPicture(slug: slug, item: item)
        } else {
            VStack(spacing: 8) {
                Image(ic: item.kind.symbol).icon(32).foregroundStyle(Color.soft)
                Text(item.name).tkFont(15, weight: .medium).foregroundStyle(Color.ink).multilineTextAlignment(.center).lineLimit(3)
            }
            .padding(12)
        }
    }

    private var noteText: some View {
        Text(Self.words(item)).tkFont(16).lineSpacing(WallLayout.lineGap).foregroundStyle(Color.ink)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16).padding(.vertical, 14)
    }

    private func chip<Mark: View>(_ text: String, @ViewBuilder _ mark: () -> Mark) -> some View {
        HStack(spacing: 6) { mark(); Text(text).tkFont(13, weight: .medium).lineLimit(1) }
            .foregroundStyle(.white)
            .padding(.leading, 8).padding(.trailing, 11).frame(minHeight: 30)
            .background(Capsule().fill(Color(white: 0.07).opacity(0.72)))
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .environment(\.colorScheme, .dark)
    }
}

/// A thing's picture, filling its place. An app's screen keeps its top in view.
struct CanvasPicture: View {
    let slug: String
    let item: CanvasItem
    @Environment(AppModel.self) private var model
    @State private var image: UIImage?
    @State private var missing = false

    var body: some View {
        Color.card
            .overlay(alignment: item.section == .screen ? .top : .center) {
                if let shown = image ?? item.assetRef.flatMap({ CanvasShelf.memory.object(forKey: $0 as NSString) }) {
                    Image(uiImage: shown).resizable().scaledToFill()
                } else if missing {
                    Image(ic: item.kind.symbol).icon(32).foregroundStyle(Color.faint).frame(maxHeight: .infinity)
                }
            }
            .clipped()
            .task(id: "\(item.assetRef ?? "")\(model.bcReady)") {
                image = await model.canvasThumbnail(slug, item)
                missing = image == nil
            }
    }
}

extension CanvasItem {
    var isNote: Bool { kind == .note || kind == .projectNotes }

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

/// What to do with one thing. Held down on the Canvas it's the short list; opened, it has everything.
struct ThingMenu: View {
    let slug: String
    let item: CanvasItem
    var openFile: (() -> Void)? = nil
    var rename: (() -> Void)? = nil
    var share: (() -> Void)? = nil
    /// Before it's removed (the opened thing closes first).
    var removing: (() -> Void)? = nil
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL

    var body: some View {
        if let u = item.url.flatMap(URL.init(string:)) { Button { openURL(u) } label: { Label("Open the site", ic: "globe") } }
        if let openFile, item.assetRef != nil, ![.picture, .link].contains(item.kind) { Button(action: openFile) { Label("Open the file", ic: "page") } }
        if let rename { Button(action: rename) { Label("Rename", ic: "pencil") } }
        Toggle(isOn: Binding(get: { item.remember }, set: { _ in model.toggleRemember(slug, item) })) {
            Label("Keep in mind", ic: "thought")
            Text("Rocket reads it with every message")
        }
        if item.section != .screen {
            let other: CanvasSection = item.section == .look ? .work : .look
            Button { model.moveCanvasItem(slug, item, to: other) } label: { Label("Move to “\(other.rawValue)”", ic: "next") }
        }
        if let share { Button(action: share) { Label("Share", ic: "share") } }
        Divider()
        Button(role: .destructive) { removing?(); model.removeCanvasItem(slug, item) } label: { Label("Remove", ic: "trash") }
    }
}

/// One box for a note and a link: a web address becomes a link by itself.
private struct NoteOrLinkSheet: View {
    var put: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        RKForm {
            TextField("Write a note, or paste a link", text: $text, axis: .vertical)
                .tkFont(17).foregroundStyle(Color.ink).lineLimit(5...12).focused($focused)
                .padding(16).frame(maxWidth: .infinity, alignment: .topLeading).cardSurface()
                .contentShape(Rectangle()).onTapGesture { focused = true }
                .accessibilityIdentifier("canvasWords")
            Button("Put it on the Canvas") { put(text); dismiss() }
                .buttonStyle(AccentButtonStyle())
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .pageHeader("Note or link")
        .fitSheet()
        .onAppear { focused = true }
    }
}

/// Nothing here yet: the places things will take, and what to do.
private struct EmptyCanvas: View {
    var body: some View {
        ZStack(alignment: .bottom) {
            // Over an empty color, so the row that runs off the side doesn't make the page wider.
            Color.clear.overlay(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 30) {
                    HStack(spacing: 10) { ForEach(0..<5, id: \.self) { _ in ghost.frame(width: 158, height: 330) } }
                    HStack(spacing: 8) { ghost.frame(width: 220, height: 150); ghost.frame(width: 146, height: 150) }
                }
                .fixedSize().padding(.horizontal, 14).padding(.top, 14)
            }
            .clipped()
            .mask(LinearGradient(stops: [.init(color: .black, location: 0.1), .init(color: .black.opacity(0.12), location: 0.62), .init(color: .clear, location: 0.8)], startPoint: .top, endPoint: .bottom))
            .accessibilityHidden(true)
            VStack(spacing: 8) {
                Text("Show Rocket what you want").tkFont(26, weight: .semibold).kerning(-0.4).foregroundStyle(Color.ink)
                Text("Add pictures, links and notes. Each screen Rocket builds lands here too.").tkFont(17).foregroundStyle(Color.soft)
            }
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: 340)
            .padding(.horizontal, 24).padding(.bottom, 96)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var ghost: some View {
        RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.ink.opacity(0.02))
            .strokeBorder(Color.ink.opacity(0.16), lineWidth: 1)
    }
}
