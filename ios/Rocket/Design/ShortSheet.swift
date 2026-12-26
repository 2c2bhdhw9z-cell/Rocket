import SwiftUI

/// Short sheets: as tall as what's in them, never more than the screen, and flush with the bottom and both sides.
///
/// iOS floats every sheet of its own that isn't full height a little above the edge, so what's behind shows underneath, and
/// it has no setting for that. So a short sheet is presented as a clear cover, and its dimming, its card and its ways out
/// (the close button, a tap above it, a pull down, VoiceOver's escape) are here. Two halves, always together:
/// `.shortSheet(item:)` where it's opened, `.fitSheet()` at the end of what's in it.
extension View {
    func shortSheet<Item: Identifiable, Inside: View>(item: Binding<Item?>, onDismiss: (() -> Void)? = nil,
                                                      @ViewBuilder content: @escaping (Item) -> Inside) -> some View {
        modifier(ShortSheet(item: item, onDismiss: onDismiss, inside: content))
    }

    func shortSheet<Inside: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil,
                                  @ViewBuilder content: @escaping () -> Inside) -> some View {
        modifier(ShortSheet(item: Binding(get: { isPresented.wrappedValue ? TheOne() : nil }, set: { if $0 == nil { isPresented.wrappedValue = false } }),
                            onDismiss: onDismiss, inside: { _ in content() }))
    }

    /// The card. `whole` lets it take the full height, `scrolls` is false for content that isn't a page (`RKForm`), and
    /// while it's `locked` only its own buttons close it.
    func fitSheet(whole: Bool = false, scrolls: Bool = true, locked: Bool = false) -> some View {
        modifier(FitSheet(whole: whole, scrolls: scrolls, locked: locked))
    }
}

private struct TheOne: Identifiable { var id: Int { 0 } }

/// What the card needs from whoever opened it.
private struct ShortSheetControl {
    /// It was asked to go: slide out, then say `gone`.
    var leaving = false
    var close: () -> Void = {}
    var gone: () -> Void = {}
}

private struct ShortSheetKey: EnvironmentKey { static let defaultValue = ShortSheetControl() }
extension EnvironmentValues {
    fileprivate var shortSheet: ShortSheetControl {
        get { self[ShortSheetKey.self] }
        set { self[ShortSheetKey.self] = newValue }
    }
}

private struct ShortSheet<Item: Identifiable, Inside: View>: ViewModifier {
    @Binding var item: Item?
    var onDismiss: (() -> Void)?
    @ViewBuilder var inside: (Item) -> Inside
    /// What's on screen: it stays until the card has slid out.
    @State private var held: Item?

    func body(content: Content) -> some View {
        content
            .fullScreenCover(item: Binding(get: { held }, set: { if $0 == nil { item = nil } })) { it in
                inside(item ?? it)
                    .environment(\.shortSheet, ShortSheetControl(leaving: item == nil, close: { item = nil }, gone: letGo))
                    .presentationBackground(.clear)
            }
            .onChange(of: item?.id, initial: true) { _, id in
                if id != nil {
                    still { held = item }
                } else if held != nil {
                    // In case the card never says it's gone.
                    Task { try? await Task.sleep(for: .seconds(0.8)); letGo() }
                }
            }
    }

    private func letGo() {
        guard held != nil, item == nil else { return }
        still { held = nil }
        onDismiss?()
    }

    /// The cover itself comes and goes without iOS's slide: only the card moves.
    private func still(_ change: () -> Void) {
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t, change)
    }
}

private struct FitSheet: ViewModifier {
    var whole: Bool
    var scrolls: Bool
    var locked: Bool
    @Environment(\.shortSheet) private var sheet
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var up = false
    @State private var height: CGFloat = 440
    @State private var room: CGFloat = 1000
    @State private var pulled: CGFloat = 0
    /// The page in the card is at its top, so a pull down moves the card instead of the page.
    @State private var atTop = true

    /// Everything shows at once, so there's nothing to scroll.
    private var fits: Bool { !scrolls || !whole && height <= room }

    func body(content: Content) -> some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(up ? (scheme == .dark ? 0.5 : 0.25) : 0).ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture { if !locked { sheet.close() } }
                .accessibilityHidden(true)
            card(content)
                .padding(.top, 10)
                .offset(y: calm ? 0 : up ? pulled : room + 300)
                .opacity(calm && !up ? 0 : 1)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height - 10 } action: { room = $0 }
        .accessibilityAction(.escape) { if !locked { sheet.close() } }
        .onAppear { withAnimation(.smooth(duration: 0.38)) { up = true } }
        .onChange(of: sheet.leaving) { _, leaving in
            withAnimation(.smooth(duration: 0.3)) { up = !leaving; if !leaving { pulled = 0 } } completion: { if leaving { sheet.gone() } }
        }
    }

    @ViewBuilder private func card(_ content: Content) -> some View {
        Group {
            if scrolls {
                content
                    .scrollDisabled(fits)
                    .onScrollGeometryChange(for: CGFloat.self) { ($0.contentSize.height + $0.contentInsets.top).rounded(.up) } action: { _, h in
                        if !whole, h > 120 { height = h }
                    }
                    .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top < 1 } action: { _, at in atTop = at }
                    .frame(maxHeight: whole ? .infinity : height)
            } else {
                content.fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
        .environment(\.rkOnSheet, true)
        .background(Color.sheet.ignoresSafeArea())
        .clipShape(TopCorners(radius: 38))
        .gesture(Pull(may: !locked && (fits || atTop), moved: { pulled = max(0, $0) }, ended: { far in
            if far > min(height, room) * 0.45 { sheet.close() } else { withAnimation(.snappy) { pulled = 0 } }
        }))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("shortSheet")
    }
}

/// A pull straight down. It's UIKit's own pan because that one lets go of the button under the finger once it starts, and
/// a page in the card waits for it, just like in iOS's own sheets.
private struct Pull: UIGestureRecognizerRepresentable {
    var may: Bool
    var moved: (CGFloat) -> Void
    /// How far it would go with the speed it was let go at.
    var ended: (CGFloat) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        context.coordinator.may = may
        return pan
    }

    func updateUIGestureRecognizer(_ pan: UIPanGestureRecognizer, context: Context) { context.coordinator.may = may }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        let y = pan.translation(in: pan.view?.window).y
        switch pan.state {
        case .changed: moved(y)
        case .ended: ended(y + pan.velocity(in: pan.view?.window).y * 0.2)
        case .cancelled, .failed: ended(0)
        default: break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var may = true

        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard may, let v = (g as? UIPanGestureRecognizer)?.velocity(in: g.view?.window) else { return false }
            return v.y > abs(v.x)
        }

        func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            other is UIPanGestureRecognizer
        }
    }
}

/// Round at the top, and on past the bottom edge.
private struct TopCorners: Shape {
    var radius: CGFloat
    func path(in r: CGRect) -> Path {
        Path(roundedRect: CGRect(x: r.minX, y: r.minY, width: r.width, height: r.height + 1000), cornerRadius: radius, style: .continuous)
    }
}
