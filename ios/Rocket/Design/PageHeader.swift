import SwiftUI

/// The top of a sheet or a page inside one: a round glass button, the title in the middle, and at most one action.
struct PageHeader: View {
    enum Leading { case none, back, close }
    /// The one thing to do here (Save, Add).
    struct Action {
        var title: String
        var enabled = true
        var busy = false
        var run: () -> Void
    }
    var title: String
    var leading: Leading = .close
    var action: Action? = nil
    /// What the round button does, when it isn't closing this page.
    var leave: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Text(title).tkFont(17, weight: .semibold).foregroundStyle(Color.ink).lineLimit(1)
                .padding(.horizontal, action == nil ? 54 : 92)
                .accessibilityAddTraits(.isHeader)
            HStack {
                switch leading {
                case .back: GlassCircle(ic: "back", label: "Back") { if let leave { leave() } else { dismiss() } }
                case .close: GlassCircle(ic: "close", label: "Close") { if let leave { leave() } else { dismiss() } }
                case .none: EmptyView()
                }
                Spacer()
                if let action {
                    if action.busy { ProgressView().frame(width: 44, height: 44) }
                    else { Button(action.title, action: action.run).buttonStyle(PillButtonStyle(prominent: true, height: 44)).disabled(!action.enabled) }
                }
            }
        }
        .frame(minHeight: 44)
        .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 10)
    }
}

extension View {
    /// Pins the header above a scroll view; what scrolls under it fades out softly.
    func pageHeader(_ title: String, leading: PageHeader.Leading = .close, action: PageHeader.Action? = nil, leave: (() -> Void)? = nil) -> some View {
        self
            .scrollEdgeEffectStyle(.soft, for: .top)
            .safeAreaBar(edge: .top, spacing: 0) { PageHeader(title: title, leading: leading, action: action, leave: leave).barFade(.top, into: .sheet) }
            .toolbar(.hidden, for: .navigationBar)
            .background { if leading == .back { SwipeBack().frame(width: 0, height: 0).accessibilityHidden(true) } }
    }
}

extension View {
    /// What scrolls under a floating bar dissolves into the page, so the clock and the bar stay easy to read.
    func barFade(_ edge: VerticalEdge, into color: Color = .ground) -> some View {
        background {
            LinearGradient(stops: [.init(color: color, location: 0), .init(color: color.opacity(0.92), location: 0.5), .init(color: color.opacity(0), location: 1)],
                           startPoint: edge == .top ? .top : .bottom, endPoint: edge == .top ? .bottom : .top)
                .padding(edge == .top ? .bottom : .top, -14)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
    }
}

/// A sheet as tall as what's in it, never more than the screen, that meets the bottom and both sides of the screen.
/// iOS floats every sheet that isn't full height a little above the edge, and what's behind shows under it. So iOS gets a
/// full-height sheet that is clear, and the part you see is drawn here.
private struct FitSheet: ViewModifier {
    var whole: Bool
    /// The content is a page that scrolls (`RKForm`); otherwise it's as tall as it wants to be.
    var scrolls: Bool
    @State private var height: CGFloat = 440
    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        VStack(spacing: 0) {
            Color.clear.contentShape(Rectangle()).onTapGesture { dismiss() }.accessibilityHidden(true)
            Group {
                if scrolls {
                    content
                        .scrollBounceBehavior(.basedOnSize)
                        .onScrollGeometryChange(for: CGFloat.self) { ($0.contentSize.height + $0.contentInsets.top).rounded(.up) } action: { _, h in
                            if !whole, h > 120 { height = h }
                        }
                        .frame(maxHeight: whole ? .infinity : height)
                } else {
                    content.fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity)
            .background(Color.sheet.ignoresSafeArea())
            .clipShape(TopCorners(radius: 38))
            .layoutPriority(1)
        }
        .environment(\.rkOnSheet, true)
        .presentationDetents([.large])
        .presentationBackground(.clear)
        .presentationCornerRadius(38)
    }
}

/// Round at the top, and on past the bottom edge.
private struct TopCorners: Shape {
    var radius: CGFloat
    func path(in r: CGRect) -> Path {
        Path(roundedRect: CGRect(x: r.minX, y: r.minY, width: r.width, height: r.height + 1000), cornerRadius: radius, style: .continuous)
    }
}

extension View {
    /// A short sheet: use it instead of `tkSheet()`, never with `presentationDetents`. `whole` lets it grow to full height.
    func fitSheet(whole: Bool = false, scrolls: Bool = true) -> some View { modifier(FitSheet(whole: whole, scrolls: scrolls)) }
}

/// Keeps the swipe from the left edge working on pushed pages, which iOS turns off when its own bar is hidden.
private struct SwipeBack: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Finder { Finder() }
    func updateUIViewController(_ c: Finder, context: Context) {}

    final class Finder: UIViewController, UIGestureRecognizerDelegate {
        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            guard let swipe = navigationController?.interactivePopGestureRecognizer else { return }
            swipe.delegate = self
            swipe.isEnabled = true
        }
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool { (navigationController?.viewControllers.count ?? 0) > 1 }
    }
}
