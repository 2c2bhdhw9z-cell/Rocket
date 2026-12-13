import SwiftUI
import WebKit
import RocketCore

extension View {
    /// Liquid Glass on iOS 26 (developer.apple.com/documentation/swiftui/view/glasseffect(_:in:)),
    /// a thin material before it.
    @ViewBuilder func rocketGlass<S: Shape>(_ shape: S, interactive: Bool = true) -> some View {
        if #available(iOS 26.0, *) {
            glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
        } else {
            background(.ultraThinMaterial, in: shape)
        }
    }
}

/// How far the app's roadmap is (done counts 1, in progress a half), or nil without a roadmap.
@MainActor func buildPercent(_ slug: String, _ model: AppModel) -> Int? {
    let ms = model.roadmap(for: slug).milestones
    guard !ms.isEmpty else { return nil }
    let done = ms.reduce(0.0) { $0 + ($1.status == .done ? 1 : $1.status == .inProgress ? 0.5 : 0) }
    return Int((done / Double(ms.count) * 100).rounded())
}

/// A web page drawn at phone size (390 × 844 points) and scaled into whatever width it gets, so
/// the preview is the real app as it looks on a phone. Taps go to the card, not the page.
struct LiveSite: UIViewRepresentable {
    var url: URL
    /// A page in the app bundle needs read access to the bundle folder (its pictures sit there).
    var readAccess: URL? = nil

    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .nonPersistent()
        let w = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 844), configuration: cfg)
        w.isUserInteractionEnabled = false
        w.scrollView.contentInsetAdjustmentBehavior = .never
        w.isOpaque = false
        w.backgroundColor = .clear
        load(w)
        return w
    }

    func updateUIView(_ w: WKWebView, context: Context) {
        if w.url?.absoluteString != url.absoluteString, !w.isLoading { load(w) }
    }

    private func load(_ w: WKWebView) {
        if url.isFileURL { w.loadFileURL(url, allowingReadAccessTo: readAccess ?? url.deletingLastPathComponent()) }
        else { w.load(URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 20)) }
    }
}

/// The app's preview: its published page live when it has one (in the demo, a page shipped with
/// Rocket), otherwise a drawn page with its name and what it's for.
struct SitePreview: View {
    var project: Project
    var width: CGFloat
    var radius: CGFloat = 34
    @Environment(AppModel.self) private var model

    var body: some View {
        let scale = width / 390
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        Group {
            if let s = source {
                LiveSite(url: s.0, readAccess: s.1)
                    .frame(width: 390, height: 844)
                    .background(Color.white)
                    .scaleEffect(scale, anchor: .topLeading)
                    .frame(width: width, height: 844 * scale, alignment: .topLeading)
            } else {
                PlaceholderSite(project: project, model: model)
                    .frame(width: 390, height: 844)
                    .scaleEffect(scale, anchor: .topLeading)
                    .frame(width: width, height: 844 * scale, alignment: .topLeading)
            }
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5))
        .accessibilityHidden(true)
    }

    private var source: (URL, URL?)? {
        if model.demo, let u = Bundle.main.url(forResource: "demo-\(project.slug)", withExtension: "html") {
            return (u, Bundle.main.resourceURL)
        }
        if let u = model.published[project.slug] { return (u, nil) }
        return nil
    }
}

/// A page for an app that isn't on the web yet: its name, what it's for and where it'll be.
struct PlaceholderSite: View {
    var project: Project
    var model: AppModel

    var body: some View {
        let ms = model.roadmap(for: project.slug).milestones
        VStack(alignment: .leading, spacing: 0) {
            Spacer().frame(height: 96)
            Text(project.name)
                .font(.system(size: 40, weight: .heavy)).kerning(-1)
                .foregroundStyle(Color(white: 0.08))
                .lineLimit(2)
            Text(ms.first?.description.isEmpty == false ? ms.first!.description : "Not on the web yet. Publish it to see it here.")
                .font(.system(size: 19)).foregroundStyle(Color(white: 0.42))
                .lineLimit(4).padding(.top, 12)
            VStack(spacing: 14) {
                ForEach(Array(ms.prefix(5).enumerated()), id: \.offset) { _, m in
                    HStack(spacing: 14) {
                        Circle().strokeBorder(Color(white: 0.8), lineWidth: 2).frame(width: 22, height: 22)
                            .overlay { if m.status == .done { Circle().fill(Color(white: 0.12)).padding(5) } }
                        Text(m.title).font(.system(size: 18, weight: .medium)).foregroundStyle(Color(white: 0.15)).lineLimit(1)
                        Spacer()
                    }
                    .padding(.horizontal, 18).frame(height: 62)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white))
                }
            }
            .padding(.top, 34)
            Spacer()
            Text("\((model.user?.login.lowercased() ?? "you")).github.io/\(project.slug)")
                .font(.system(size: 15, weight: .medium)).foregroundStyle(Color(white: 0.55))
                .padding(.bottom, 48)
        }
        .padding(.horizontal, 28)
        .frame(width: 390, height: 844, alignment: .topLeading)
        .background(Color(red: 0.96, green: 0.96, blue: 0.95))
    }
}
