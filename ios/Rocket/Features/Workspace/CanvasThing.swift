import QuickLook
import RocketCore
import SwiftUI

/// One thing from the Canvas, as big as the screen lets it be. It grows out of its place. Draw on it with a finger, say
/// what to change, and both go to the chat. Your own notes are written on right here.
struct CanvasThing: View {
    let project: Project
    let opened: CanvasItem
    /// It went to the chat.
    var sent: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(CanvasStage.self) private var stage
    @Environment(\.accessibilityReduceMotion) private var calm
    @Environment(\.openURL) private var openURL
    @ScaledMetric(relativeTo: .body) private var noteSize: CGFloat = 19
    /// Drawing on things was shown once.
    @AppStorage("canvasDrawShown") private var taught = false
    @State private var grown = false
    @State private var gone = false
    /// The space between the title and the message box, on the screen.
    @State private var room: CGRect?
    @State private var picture: UIImage?
    @State private var inks: [Ink] = []
    @State private var drawing: Ink?
    @State private var drawingFrom: CGPoint?
    @State private var words = ""
    @State private var note = ""
    @State private var lesson: CGFloat = 0
    @State private var lessonFades = false
    @State private var renaming = false
    @State private var newName = ""
    @State private var file: URL?
    @State private var sharing: Sharing?
    @State private var problem: String?

    private struct Sharing: Identifiable { let id = UUID(); let items: [Any] }

    private var slug: String { project.slug }
    private var item: CanvasItem { model.canvas(slug).items.first { $0.id == opened.id } ?? opened }
    private var mine: Bool { item.kind == .note && item.addedBy == .owner }
    private var image: UIImage? { picture ?? opened.assetRef.flatMap { CanvasShelf.memory.object(forKey: $0 as NSString) } }

    var body: some View {
        let place = rect
        ZStack {
            Color.ground.opacity(grown ? 1 : 0).ignoresSafeArea()
            GeometryReader { g in
                let at = g.frame(in: .global).origin
                let shape = RoundedRectangle(cornerRadius: grown || calm ? opened.section == .screen ? place.width * 0.115 : 24 : stage.radius, style: .continuous)
                inside
                    .frame(width: place.width, height: place.height)
                    .clipShape(shape)
                    .overlay(shape.strokeBorder(Color.ink.opacity(0.14), lineWidth: 0.5).allowsHitTesting(false))
                    .opacity(grown || !calm && stage.source != nil ? 1 : 0)
                    .position(x: place.midX - at.x, y: place.midY - at.y)
            }
            .ignoresSafeArea()
            VStack(spacing: 0) {
                header
                Color.clear.frame(maxWidth: .infinity, maxHeight: .infinity)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { settle($0) }
                    .allowsHitTesting(false)
                foot
            }
            .opacity(grown ? 1 : 0)
        }
        .opacity(gone ? 0 : 1)
        .accessibilityAction(.escape) { close() }
        .task {
            note = item.text ?? ""
            guard opened.hasPicture else { return }
            picture = await model.canvasPicture(slug, opened)
        }
        .task { await showDrawing() }
        .quickLookPreview($file)
        .sheet(item: $sharing) { s in ActivitySheet(items: s.items).ignoresSafeArea() }
        .alert("Rename", isPresented: $renaming) {
            TextField("Name", text: $newName)
            Button("Save") { model.renameCanvasItem(slug, item, to: newName) }
            Button("Cancel", role: .cancel) {}
        }
    }

    // MARK: Where it is

    private var rect: CGRect {
        guard let room else { return stage.source ?? .zero }
        let big = fit(room)
        return grown || calm ? big : stage.source ?? big.insetBy(dx: big.width * 0.08, dy: big.height * 0.08)
    }

    /// As big as it gets in its own shape, in the middle.
    private func fit(_ room: CGRect) -> CGRect {
        let w = max(80, min(640, room.width - 28)), h = max(120, room.height - 16)
        let shape: CGFloat
        if let image { shape = image.size.width / max(1, image.size.height) }
        else if let known = opened.assetRef.flatMap({ model.canvasShapes[$0] }) { shape = known }
        else if item.isNote { shape = w / min(h, max(190, WallLayout.tall(note.isEmpty ? item.text ?? "" : note, w - 8, min(noteSize, 38)) + 30)) }
        else { shape = w / min(h, 250) }
        let width = min(w, h * shape), height = width / shape
        return CGRect(x: room.midX - width / 2, y: room.midY - height / 2, width: width, height: height)
    }

    /// The first time there's a place for it, it grows into it. Later the picture makes room when the message box or the
    /// keyboard comes up.
    private func settle(_ now: CGRect) {
        guard now.height > 60 else { return }
        guard room != nil else {
            room = now
            Task { withAnimation(calm ? .easeOut(duration: 0.2) : .smooth(duration: 0.46)) { grown = true } }
            return
        }
        withAnimation(.smooth(duration: 0.25)) { room = now }
    }

    private func close(then: (() -> Void)? = nil) {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        if mine { model.editCanvasNote(slug, item, note) }
        withAnimation(calm ? .easeOut(duration: 0.2) : .smooth(duration: 0.42)) {
            grown = false
            inks = []; lessonFades = true
        } completion: { stage.close(); then?() }
    }

    // MARK: The thing itself

    @ViewBuilder private var inside: some View {
        if opened.hasPicture {
            Color.card
                .overlay(alignment: opened.section == .screen ? .top : .center) {
                    if let image { Image(uiImage: image).resizable().scaledToFill() }
                    else { ProgressView().frame(maxHeight: .infinity) }
                }
                .overlay {
                    GeometryReader { g in
                        ZStack {
                            ForEach(inks + [drawing].compactMap { $0 }) { InkLine(ink: $0) }
                            InkLine(ink: opened.section == .screen ? .onScreen : .onPicture, to: lesson).opacity(lessonFades ? 0 : 1)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Rectangle())
                        .gesture(pen(g.size), including: grown && image != nil ? .all : .none)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(inks.isEmpty ? item.name : "\(item.name), with your drawing")
                .accessibilityAddTraits(.isImage)
                .accessibilityIdentifier("canvasPicture")
        } else if item.isNote {
            Color.card.overlay(alignment: .topLeading) {
                Group {
                    if mine {
                        TextEditor(text: $note).scrollContentBackground(.hidden)
                            .padding(.horizontal, 13).padding(.vertical, 12)
                            .accessibilityLabel(item.name)
                    } else {
                        ScrollView {
                            Text(MessageRow.rich(item.text ?? item.title)).frame(maxWidth: .infinity, alignment: .leading)
                                .textSelection(.enabled).padding(.horizontal, 18).padding(.vertical, 20)
                        }
                    }
                }
                .tkFont(19).lineSpacing(WallLayout.lineGap).foregroundStyle(Color.ink)
                .opacity(grown ? 1 : 0)
            }
        } else {
            Color.card.overlay {
                VStack(spacing: 14) {
                    Image(ic: item.kind.symbol).icon(44).foregroundStyle(Color.soft)
                    VStack(spacing: 3) {
                        Text(item.name).tkFont(19, weight: .medium).foregroundStyle(Color.ink).lineLimit(3)
                        Text(item.site ?? [item.kindName, item.size.map { ByteCountFormatter.string(fromByteCount: Int64($0), countStyle: .file) }].compactMap { $0 }.joined(separator: ", "))
                            .tkFont(15).foregroundStyle(Color.soft).lineLimit(1)
                    }
                    if let u = item.url.flatMap(URL.init(string:)) { Button("Open the site") { openURL(u) }.buttonStyle(PillButtonStyle(height: 44)) }
                    else if item.assetRef != nil { Button("Open the file") { openFile() }.buttonStyle(PillButtonStyle(height: 44)) }
                }
                .multilineTextAlignment(.center).padding(20)
                .opacity(grown ? 1 : 0)
            }
        }
    }

    // MARK: Around it

    private var header: some View {
        ZStack {
            Text(item.name).tkFont(17, weight: .semibold).foregroundStyle(Color.ink).lineLimit(1)
                .padding(.horizontal, 58).accessibilityAddTraits(.isHeader)
            HStack {
                GlassCircle(ic: "close", size: 48, label: "Close") { close() }
                Spacer()
                Menu {
                    ThingMenu(slug: slug, item: item, openFile: { openFile() }, rename: { newName = item.name; renaming = true }, share: { share() },
                              removing: { stage.close() })
                } label: {
                    Image(ic: "more").icon(25).foregroundStyle(Color.ink).frame(width: 48, height: 48).contentShape(Circle())
                }
                .menuOrder(.fixed).buttonStyle(.plain)
                .rocketGlass(Circle())
                .accessibilityLabel("More")
            }
        }
        .padding(.horizontal, 14).padding(.top, 6).padding(.bottom, 8)
    }

    private var foot: some View {
        VStack(spacing: 10) {
            ZStack {
                if inks.isEmpty {
                    Text(problem ?? line).tkFont(15).lineSpacing(2).foregroundStyle(problem == nil ? Color.soft : Color.need)
                        .multilineTextAlignment(.center).lineLimit(4).fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 14).transition(.opacity)
                } else {
                    Button { withAnimation(.snappy) { _ = inks.popLast() } } label: {
                        HStack(spacing: 7) { Image(ic: "undo").icon(20); Text("Undo").tkFont(15, weight: .medium) }
                            .foregroundStyle(Color.ink).padding(.leading, 12).padding(.trailing, 16).frame(minHeight: 44).contentShape(Capsule())
                    }
                    .buttonStyle(.plain).rocketGlass(Capsule()).transition(.opacity)
                }
            }
            .frame(minHeight: 44)
            .animation(.smooth(duration: 0.2), value: inks.isEmpty)
            Composer(draft: $words, attachments: .constant([]), placeholder: opened.hasPicture ? "Draw on it, or just say it" : "Say what to do with it",
                     canSend: true, slug: slug, plain: true, ready: !inks.isEmpty, send: send)
        }
        .padding(.horizontal, 14).padding(.bottom, 6)
        .frame(maxWidth: 700)
    }

    /// What Rocket took from it, or where it stands with it.
    private var line: String {
        if model.canvasLooking.contains(item.id) { return "Rocket is looking at it." }
        if let s = item.summary, !s.isEmpty { return s }
        if item.section == .screen { return "This is how your app looked \(shortAgo(item.updatedAt))." }
        return item.addedBy == .agent ? "Rocket put this here." : "Rocket hasn’t looked at this yet."
    }

    // MARK: Drawing

    private func pen(_ size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { v in
                if drawing == nil || drawingFrom != v.startLocation {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    taught = true
                    withAnimation(.easeOut(duration: 0.2)) { lessonFades = true }
                    drawing = Ink()
                    drawingFrom = v.startLocation
                }
                drawing?.points.append(CGPoint(x: min(1, max(0, v.location.x / size.width)), y: min(1, max(0, v.location.y / size.height))))
            }
            .onEnded { _ in
                if let d = drawing, d.points.count > 2 { inks.append(d) }
                drawing = nil
            }
    }

    /// The very first time, a circle draws itself once and fades, to show that a finger works here.
    private func showDrawing() async {
        if model.demo, LaunchOptions.screen == "canvas-draw" {
            try? await Task.sleep(for: .seconds(0.7))
            inks = [.onScreen]
            words = "Make this line bigger"
            return
        }
        guard opened.hasPicture, !taught, !calm else { return }
        try? await Task.sleep(for: .seconds(0.65))
        guard !Task.isCancelled, grown, inks.isEmpty, drawing == nil else { return }
        taught = true
        withAnimation(.easeInOut(duration: 0.95)) { lesson = 1 }
        try? await Task.sleep(for: .seconds(1.6))
        withAnimation(.easeOut(duration: 0.5)) { lessonFades = true }
    }

    // MARK: What it does

    private func send() {
        let what = words.trimmingCharacters(in: .whitespacesAndNewlines)
        if mine { model.editCanvasNote(slug, item, note) }
        model.sendFromCanvas(slug, item, what.isEmpty ? "Change this part." : what, picture: marked())
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        sent()
        withAnimation(.easeOut(duration: 0.25)) { gone = true } completion: { stage.close() }
    }

    /// The picture with the drawing on it, as the chat and Rocket get it.
    private func marked() -> Data? {
        guard opened.hasPicture, let image else { return nil }
        let full = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        let k = min(1, 1600 / max(full.width, full.height, 1))
        let area = CGRect(x: 0, y: 0, width: (full.width * k).rounded(), height: (full.height * k).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1; format.opaque = true
        let shown = room.map { fit($0).width } ?? 374
        return UIGraphicsImageRenderer(size: area.size, format: format).jpegData(withCompressionQuality: 0.85) { c in
            UIColor(Color.card).setFill(); c.fill(area)
            image.draw(in: area)
            for ink in inks {
                let p = UIBezierPath(cgPath: ink.path(in: area).cgPath)
                p.lineCapStyle = .round; p.lineJoinStyle = .round
                p.lineWidth = Ink.edge * area.width / shown; UIColor(white: 1, alpha: 0.92).setStroke(); p.stroke()
                p.lineWidth = Ink.width * area.width / shown; UIColor(Ink.color).setStroke(); p.stroke()
            }
        }
    }

    private func openFile() {
        problem = nil
        Task {
            do { file = try await model.canvasFileURL(slug, item) }
            catch { problem = (error as? FriendlyError)?.message ?? "Rocket couldn't open that file. Try again." }
        }
    }

    private func share() {
        if let u = item.url.flatMap(URL.init(string:)) { sharing = Sharing(items: [u]); return }
        if item.isNote { sharing = Sharing(items: [note.isEmpty ? item.title : note]); return }
        problem = nil
        Task {
            if let u = try? await model.canvasFileURL(slug, item) { sharing = Sharing(items: [u]) }
            else if let image { sharing = Sharing(items: [image]) }
            else { problem = "Rocket couldn't get that file. Try again." }
        }
    }
}

/// One line drawn with a finger. Its points are parts of the picture, so it stays where it was drawn at any size.
struct Ink: Shape, Identifiable {
    let id = UUID()
    var points: [CGPoint] = []

    static let color = Color(.sRGB, red: 1, green: 47 / 255, blue: 95 / 255, opacity: 1)
    static let width: CGFloat = 5
    /// The white line under it, which keeps it readable on a pink picture.
    static let edge: CGFloat = 7.75

    func path(in r: CGRect) -> Path {
        let q = points.map { CGPoint(x: r.minX + $0.x * r.width, y: r.minY + $0.y * r.height) }
        return Path { p in
            guard let first = q.first, let last = q.last else { return }
            p.move(to: first)
            if q.count > 2 { for i in 1..<(q.count - 1) { p.addQuadCurve(to: CGPoint(x: (q[i].x + q[i + 1].x) / 2, y: (q[i].y + q[i + 1].y) / 2), control: q[i]) } }
            p.addLine(to: last)
        }
    }

    /// A circle, a little loose, like a finger draws it: round a line of an app's screen, or round the middle of a picture.
    static let onScreen = loop(CGPoint(x: 0.5, y: 0.27), 0.4, 0.055)
    static let onPicture = loop(CGPoint(x: 0.5, y: 0.5), 0.3, 0.2)

    private static func loop(_ c: CGPoint, _ rx: Double, _ ry: Double) -> Ink {
        var ink = Ink()
        ink.points = (0..<56).map { i in
            let a = -2.2 + Double(i) / 52 * 2 * .pi, grow = 1 + Double(i) * 0.0011
            return CGPoint(x: c.x + cos(a) * rx * grow, y: c.y + sin(a) * ry * grow)
        }
        return ink
    }
}

/// How a drawn line looks: Rocket's pink with a thin white edge.
struct InkLine: View {
    var ink: Ink
    var to: CGFloat = 1

    var body: some View {
        ZStack {
            ink.trim(from: 0, to: to).stroke(.white.opacity(0.92), style: StrokeStyle(lineWidth: Ink.edge, lineCap: .round, lineJoin: .round))
            ink.trim(from: 0, to: to).stroke(Ink.color, style: StrokeStyle(lineWidth: Ink.width, lineCap: .round, lineJoin: .round))
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Something Rocket put on the Canvas in this reply, with its picture. It opens right here.
struct CanvasCard: View {
    let slug: String
    let item: CanvasItem
    /// Its place in the chat, apart from the one on the Canvas.
    let place: String
    @Environment(CanvasStage.self) private var stage: CanvasStage?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        Button { stage?.show(item, from: place, radius: 14) } label: {
            HStack(spacing: 12) {
                Group {
                    if item.hasPicture { CanvasPicture(slug: slug, item: item) }
                    else { Image(ic: item.kind.symbol).icon(26).foregroundStyle(Color.soft).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.raised) }
                }
                .frame(width: 62, height: item.section == .screen ? 112 : 62)
                .clipShape(shape).overlay(shape.strokeBorder(Color.ink.opacity(0.18), lineWidth: 0.5))
                .canvasPlace(place, stage)
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.name).tkFont(17, weight: .medium).foregroundStyle(Color.ink).lineLimit(2)
                    Text("On the Canvas").tkFont(14.5).foregroundStyle(Color.soft)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(Press(scale: 0.98))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("canvasCard")
    }
}
