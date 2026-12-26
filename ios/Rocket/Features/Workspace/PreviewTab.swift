import SwiftUI
import WebKit
import RocketCore

/// The app itself, running on Rocket's computer, in a phone you can use.
struct PreviewTab: View {
    let project: Project
    var onSent: () -> Void = {}
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.openURL) private var openURL
    @State private var reload = 0
    @State private var pointing = false
    @State private var pointed: PointedPart? = PointedPart.demo
    @State private var web = WebHandle()

    var body: some View {
        let url = model.previewURLs[project.slug]
        Group {
            if let url { phone(url) }
            else if let page = demoPage { phone(page) }
            else if let state = model.previewState[project.slug] { waiting(state) }
            else {
                EmptyStateCard(icon: "preview", title: "See your app", text: "Rocket starts it here so you can try it. It stops by itself when you're not looking.") {
                    Button("Start it") { Task { await model.startPreview(project.slug) } }.buttonStyle(CompactCapsuleStyle(prominent: true, height: 50))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .safeAreaBar(edge: .bottom, spacing: 0) { if let url = url ?? demoPage { tools(url) } }
        .task(id: model.buildComputer.isReady) {
            if model.buildComputer.isReady, model.previewURLs[project.slug] == nil, model.previewState[project.slug] == nil, demoPage == nil {
                await model.startPreview(project.slug)
            }
        }
        .onChange(of: model.jobTick[project.slug]) { _, _ in reload += 1 }
        .sheet(item: $pointed) { p in
            PointChangeSheet(part: p) { instruction in
                let jpeg = p.snapshot.jpegData(compressionQuality: 0.8)
                Task { await model.sendChat(p.message(instruction), slug: project.slug, milestoneId: nil, images: jpeg.map { [$0] } ?? []) }
                onSent()
            }
            .presentationDetents([.medium, .large])
        }
    }

    /// The page is laid out at a real phone's width and scaled to fit, so it looks like it will on a phone.
    private func phone(_ url: URL) -> some View {
        GeometryReader { g in
            let w = min(320, g.size.width * 0.76), h = max(200, g.size.height - 30)
            let scale = w / 390
            let shape = RoundedRectangle(cornerRadius: 36, style: .continuous)
            WebPreview(url: url, reload: reload, handle: web, slug: project.slug)
                .overlay {
                    if pointing {
                        CircleOverlay(web: web) { p in
                            pointed = p
                            pointing = false
                        }
                    }
                }
                .frame(width: 390, height: h / scale)
                .scaleEffect(scale, anchor: .topLeading)
                .frame(width: w, height: h, alignment: .topLeading)
                .background(Color.white)
                .clipShape(shape)
                .padding(7)
                .background(RoundedRectangle(cornerRadius: 43, style: .continuous).fill(Color(white: 0.09)))
                .overlay(RoundedRectangle(cornerRadius: 43, style: .continuous).strokeBorder(Color(white: 0.23), lineWidth: 1))
                .shadow(color: .black.opacity(0.4), radius: 30, y: 16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .padding(.top, 8)
        }
    }

    private func tools(_ url: URL) -> some View {
        HStack(spacing: 10) {
            Button { withAnimation(.smooth(duration: 0.2)) { pointing.toggle() } } label: {
                HStack(spacing: 9) {
                    Image(ic: pointing ? "close" : "point").icon(21)
                    Text(pointing ? "Tap or circle it" : "Point at a change").tkFont(16, weight: .medium).lineLimit(1).minimumScaleFactor(0.8)
                }
                .foregroundStyle(Color.ink)
                .frame(maxWidth: .infinity, minHeight: 52).contentShape(Capsule())
            }
            .buttonStyle(.plain).rocketGlass(Capsule())
            .accessibilityLabel(pointing ? "Stop pointing" : "Point at something to change")
            GlassCircle(ic: "reload", size: 52, label: "Reload") { reload += 1 }
            Menu {
                Button { openURL(url) } label: { Label("Open in Safari", ic: "globe") }
                ShareLink(item: url) { Label("Share the link", ic: "share") }
            } label: { Image(ic: "share").icon(24).foregroundStyle(Color.ink).frame(width: 52, height: 52).contentShape(Circle()) }
            .buttonStyle(.plain).rocketGlass(Circle())
            .accessibilityLabel("Share")
        }
        .padding(.horizontal, 14)
    }

    private func waiting(_ state: String) -> some View {
        let going = state.hasSuffix("…")
        return EmptyStateCard(icon: "preview", title: going ? "Starting your app" : "It didn’t start", text: state) {
            if going { ProgressView() }
            else { Button("Try again") { Task { await model.startPreview(project.slug) } }.buttonStyle(CompactCapsuleStyle(prominent: true, height: 50)) }
        }
    }

    /// The screenshot run shows a page that ships with Rocket.
    private var demoPage: URL? { model.demo ? Bundle.main.url(forResource: "demo-\(project.slug)", withExtension: "html") : nil }
}

/// The part of the preview the owner tapped: what it is, and a screenshot with it outlined.
struct PointedPart: Identifiable {
    let id = UUID()
    var tag: String
    var text: String
    var selector: String
    var snapshot: UIImage

    var label: String {
        let kind = ["button": "Button", "a": "Link", "img": "Picture", "input": "Text field", "h1": "Heading", "h2": "Heading", "h3": "Heading", "p": "Text"][tag] ?? "Part"
        return text.isEmpty ? kind : "\(kind): “\(text.prefix(60))”"
    }

    func message(_ instruction: String) -> String {
        "\(instruction)\n\nIn the preview I pointed at this part: <\(tag)>\(text.isEmpty ? "" : " “\(text.prefix(120))”") (CSS selector: \(selector)). The attached screenshot has it outlined."
    }

    @MainActor static var demo: PointedPart? {
        guard LaunchOptions.screen == "workspace-point" else { return nil }
        let size = CGSize(width: 390, height: 520)
        let img = UIGraphicsImageRenderer(size: size).image { ctx in
            UIColor(white: 0.97, alpha: 1).setFill(); ctx.fill(CGRect(origin: .zero, size: size))
            ("Club scores" as NSString).draw(at: CGPoint(x: 24, y: 40), withAttributes: [.font: UIFont.boldSystemFont(ofSize: 28), .foregroundColor: UIColor.black])
            UIColor(white: 0.9, alpha: 1).setFill()
            for i in 0..<3 { UIBezierPath(roundedRect: CGRect(x: 24, y: 110 + CGFloat(i) * 90, width: 342, height: 72), cornerRadius: 14).fill() }
            UIColor.systemBlue.setFill()
            UIBezierPath(roundedRect: CGRect(x: 24, y: 400, width: 140, height: 40), cornerRadius: 10).fill()
            ("Add match" as NSString).draw(at: CGPoint(x: 50, y: 410), withAttributes: [.font: UIFont.boldSystemFont(ofSize: 16), .foregroundColor: UIColor.white])
            WebHandle.outline(CGRect(x: 24, y: 400, width: 140, height: 40), in: ctx.cgContext)
        }
        return PointedPart(tag: "button", text: "Add match", selector: "main > button.add", snapshot: img)
    }
}

/// "What should change?" for the part the owner pointed at.
struct PointChangeSheet: View {
    let part: PointedPart
    var send: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        RKForm {
            HStack(alignment: .top, spacing: 14) {
                Image(uiImage: part.snapshot).resizable().scaledToFit()
                    .frame(maxWidth: 96, maxHeight: 130)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                VStack(alignment: .leading, spacing: 4) {
                    Text(part.label).tkFont(17, weight: .semibold).foregroundStyle(Color.ink).lineLimit(3)
                    Text("Rocket gets this picture with the part marked.").tkFont(14.5).foregroundStyle(Color.soft)
                }
                Spacer(minLength: 0)
            }
            RKSection { TextField("What should change?", text: $text, axis: .vertical).lineLimit(3...6).focused($focused) }
            Button("Send to the chat") { send(words); dismiss() }.buttonStyle(AccentButtonStyle(enabled: !words.isEmpty)).disabled(words.isEmpty)
        }
        .pageHeader("Change this")
        .tkSheet()
        .onAppear { focused = true }
    }
}

/// Lets the preview screen ask its web view what's under a finger, and take its picture.
@MainActor
final class WebHandle {
    weak var webView: WKWebView?

    private static let probe = """
    const el = document.elementFromPoint(x, y);
    if (!el) return null;
    function sel(e) {
      const parts = [];
      while (e && e.nodeType === 1 && parts.length < 5) {
        let s = e.tagName.toLowerCase();
        if (e.id) { parts.unshift(s + '#' + e.id); break; }
        const c = Array.from(e.classList).slice(0, 2);
        if (c.length) s += '.' + c.join('.');
        const p = e.parentElement;
        if (p) { const same = Array.from(p.children).filter(k => k.tagName === e.tagName); if (same.length > 1) s += ':nth-of-type(' + (same.indexOf(e) + 1) + ')'; }
        parts.unshift(s); e = p;
      }
      return parts.join(' > ');
    }
    const r = el.getBoundingClientRect();
    const text = (el.innerText || el.getAttribute('alt') || el.getAttribute('aria-label') || el.getAttribute('placeholder') || '').trim().replace(/\\s+/g, ' ').slice(0, 160);
    return { tag: el.tagName.toLowerCase(), text: text, selector: sel(el), x: r.x, y: r.y, w: r.width, h: r.height };
    """


    private static let inBox = """
    const box = { l: x, t: y, r: x + w, b: y + h, a: Math.max(1, w * h) };
    function sel(e) {
      const parts = [];
      while (e && e.nodeType === 1 && parts.length < 5) {
        let s = e.tagName.toLowerCase();
        if (e.id) { parts.unshift(s + '#' + e.id); break; }
        const c = Array.from(e.classList).slice(0, 2);
        if (c.length) s += '.' + c.join('.');
        const p = e.parentElement;
        if (p) { const same = Array.from(p.children).filter(k => k.tagName === e.tagName); if (same.length > 1) s += ':nth-of-type(' + (same.indexOf(e) + 1) + ')'; }
        parts.unshift(s); e = p;
      }
      return parts.join(' > ');
    }
    function info(el) {
      const r = el.getBoundingClientRect();
      const text = (el.innerText || el.getAttribute('alt') || el.getAttribute('aria-label') || el.getAttribute('placeholder') || '').trim().replace(/\\s+/g, ' ').slice(0, 160);
      return { tag: el.tagName.toLowerCase(), text: text, selector: sel(el), x: r.x, y: r.y, w: r.width, h: r.height };
    }
    let best = null, bestScore = 0;
    for (const el of document.querySelectorAll('body *')) {
      const r = el.getBoundingClientRect();
      if (r.width < 2 || r.height < 2) continue;
      const l = Math.max(box.l, r.x), t = Math.max(box.t, r.y), right = Math.min(box.r, r.x + r.width), b = Math.min(box.b, r.y + r.height);
      const o = Math.max(0, right - l) * Math.max(0, b - t);
      if (o <= 0) continue;
      const area = r.width * r.height;
      const score = (o / area) * (o / box.a) / Math.sqrt(area);
      if (score > bestScore) { bestScore = score; best = el; }
    }
    return best ? info(best) : null;
    """

    func part(at point: CGPoint) async -> PointedPart? {
        guard let v = webView else { return nil }
        let zoom = max(v.scrollView.zoomScale, 0.01)
        let x = point.x / zoom, y = point.y / zoom
        guard let raw = try? await v.callAsyncJavaScript(Self.probe, arguments: ["x": x, "y": y], contentWorld: .defaultClient),
              let d = raw as? [String: Any] else { return nil }
        let rect = CGRect(x: (d["x"] as? Double ?? 0) * zoom, y: (d["y"] as? Double ?? 0) * zoom,
                          width: (d["w"] as? Double ?? 0) * zoom, height: (d["h"] as? Double ?? 0) * zoom)
        guard let shot = try? await v.takeSnapshot(configuration: nil) else { return nil }
        let marked = UIGraphicsImageRenderer(size: shot.size).image { ctx in
            shot.draw(at: .zero)
            Self.outline(rect, in: ctx.cgContext)
        }
        return PointedPart(tag: d["tag"] as? String ?? "", text: d["text"] as? String ?? "", selector: d["selector"] as? String ?? "", snapshot: marked)
    }


    /// A short path is a tap; a longer one uses the circled area and picks the tightest part inside it.
    func part(along path: [CGPoint]) async -> PointedPart? {
        guard let first = path.first else { return nil }
        var length: CGFloat = 0
        var minX = first.x, minY = first.y, maxX = first.x, maxY = first.y
        var sx: CGFloat = 0, sy: CGFloat = 0
        var prev = first
        for pt in path {
            length += hypot(pt.x - prev.x, pt.y - prev.y)
            minX = min(minX, pt.x); minY = min(minY, pt.y)
            maxX = max(maxX, pt.x); maxY = max(maxY, pt.y)
            sx += pt.x; sy += pt.y
            prev = pt
        }
        if length < 24 { return await part(at: first) }
        let box = CGRect(x: minX, y: minY, width: max(1, maxX - minX), height: max(1, maxY - minY))
        if let inside = await part(in: box) { return inside }
        return await part(at: CGPoint(x: sx / CGFloat(path.count), y: sy / CGFloat(path.count)))
    }

    func part(in box: CGRect) async -> PointedPart? {
        guard let v = webView else { return nil }
        let zoom = max(v.scrollView.zoomScale, 0.01)
        let args: [String: Double] = ["x": box.minX / zoom, "y": box.minY / zoom, "w": box.width / zoom, "h": box.height / zoom]
        guard let raw = try? await v.callAsyncJavaScript(Self.inBox, arguments: args, contentWorld: .defaultClient),
              let d = raw as? [String: Any] else { return nil }
        let rect = CGRect(x: (d["x"] as? Double ?? 0) * zoom, y: (d["y"] as? Double ?? 0) * zoom,
                          width: (d["w"] as? Double ?? 0) * zoom, height: (d["h"] as? Double ?? 0) * zoom)
        guard let shot = try? await v.takeSnapshot(configuration: nil) else { return nil }
        let marked = UIGraphicsImageRenderer(size: shot.size).image { ctx in
            shot.draw(at: .zero)
            Self.outline(rect, in: ctx.cgContext)
        }
        return PointedPart(tag: d["tag"] as? String ?? "", text: d["text"] as? String ?? "", selector: d["selector"] as? String ?? "", snapshot: marked)
    }

    nonisolated static func outline(_ rect: CGRect, in c: CGContext) {
        c.setStrokeColor(UIColor.systemRed.cgColor)
        c.setLineWidth(4)
        c.addPath(UIBezierPath(roundedRect: rect.insetBy(dx: -6, dy: -6), cornerRadius: 10).cgPath)
        c.strokePath()
    }
}


/// Finger path on the preview: a short press is a tap; a longer path is a circle around a part.
struct CircleOverlay: View {
    var web: WebHandle
    var picked: (PointedPart) -> Void
    @State private var points: [CGPoint] = []

    var body: some View {
        Color.white.opacity(0.001)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .local)
                    .onChanged { v in points.append(v.location) }
                    .onEnded { v in
                        let path = points + [v.location]
                        points = []
                        Task {
                            if let p = await web.part(along: path) { picked(p) }
                        }
                    }
            )
            .overlay {
                if points.count > 1 {
                    Path { p in
                        p.move(to: points[0])
                        for pt in points.dropFirst() { p.addLine(to: pt) }
                    }
                    .stroke(Color.bad, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                    .allowsHitTesting(false)
                }
            }
    }
}

/// WKWebView wrapper. Only the preview's own address loads here; links elsewhere open in Safari.
struct WebPreview: UIViewRepresentable {
    var url: URL
    var reload: Int
    var handle: WebHandle? = nil
    /// The project, so a finished load keeps a picture for the "done" notification.
    var slug: String? = nil

    func makeCoordinator() -> Coordinator { let c = Coordinator(home: url); c.slug = slug; return c }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        let v = WKWebView(frame: .zero, configuration: config)
        v.navigationDelegate = context.coordinator
        v.allowsBackForwardNavigationGestures = true
        Self.open(url, in: v)
        context.coordinator.lastReload = reload
        handle?.webView = v
        return v
    }

    func updateUIView(_ v: WKWebView, context: Context) {
        if handle?.webView !== v { handle?.webView = v }
        if context.coordinator.home != url { context.coordinator.home = url; Self.open(url, in: v) }
        else if context.coordinator.lastReload != reload { context.coordinator.lastReload = reload; v.reload() }
    }

    private static func open(_ url: URL, in v: WKWebView) {
        if url.isFileURL { v.loadFileURL(url, allowingReadAccessTo: Bundle.main.resourceURL ?? url) } else { v.load(URLRequest(url: url)) }
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate {
        var home: URL
        var lastReload = 0
        var slug: String?
        init(home: URL) { self.home = home }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            guard let slug else { return }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(1))
                if let img = try? await webView.takeSnapshot(configuration: nil) { PreviewShots.save(img, slug) }
            }
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard let u = navigationAction.request.url else { return .cancel }
            if u.host == home.host || u.scheme == "about" || (u.isFileURL && home.isFileURL) { return .allow }
            await UIApplication.shared.open(u)
            return .cancel
        }
    }
}
