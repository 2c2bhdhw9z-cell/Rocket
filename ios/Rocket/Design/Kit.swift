import SwiftUI
import RocketCore

/// The colors by role, for views that already carry one around.
struct TK {
    let scheme: ColorScheme
    let appearance: Appearance

    var dark: Bool { scheme == .dark }
    var page: Color { .ground }
    var surface: Color { .card }
    var raised: Color { .raised }
    var sheet: Color { .sheet }
    var hairline: Color { .line }
    var text: Color { .ink }
    var secondary: Color { .soft }
    var tertiary: Color { .faint }
    static let done = Color.good
    static let added = Color.good
    static let removed = Color.bad
}

extension View {
    /// The page color behind a whole screen.
    func tkPage() -> some View { background(Color.ground.ignoresSafeArea()) }

    /// A sheet: its own dark surface, big round corners, and groups a step lighter.
    func tkSheet() -> some View {
        environment(\.rkOnSheet, true)
            .background(Color.sheet.ignoresSafeArea())
            .presentationBackground(Color.sheet)
            .presentationCornerRadius(38)
    }

    /// Liquid Glass.
    func rocketGlass<S: Shape>(_ shape: S, interactive: Bool = true) -> some View {
        glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
    }
}

/// Reads the colors for the current scheme.
struct WithTK<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(Appearance.self) private var appearance
    @ViewBuilder var content: (TK) -> Content
    var body: some View { content(TK(scheme: scheme, appearance: appearance)) }
}

/// Whether groups sit on a sheet or on the page, so they pick the right gray.
private struct OnSheetKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var rkOnSheet: Bool {
        get { self[OnSheetKey.self] }
        set { self[OnSheetKey.self] = newValue }
    }
}

/// A round glass button with one icon.
struct GlassCircle: View {
    var ic: String
    var size: CGFloat = 44
    var label: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(ic: ic).icon(size * 0.52).foregroundStyle(Color.ink)
                .frame(width: size, height: size)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .rocketGlass(Circle())
        .accessibilityLabel(label)
    }
}

/// A thin bar: how much is used or done.
struct FuelBar: View {
    var fraction: Double
    var tint: Color = .ink
    var height: CGFloat = 6
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.ink.opacity(0.12))
                Capsule().fill(tint).frame(width: max(height, g.size.width * min(1, max(0, fraction))))
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// How full the chat's memory is.
struct ContextRing: View {
    var fraction: Double
    var size: CGFloat = 22
    var lineWidth: CGFloat = 2.5

    var body: some View {
        ZStack {
            Circle().inset(by: lineWidth / 2).stroke(Color.ink.opacity(0.15), lineWidth: lineWidth)
            Circle().inset(by: lineWidth / 2).trim(from: 0, to: min(1, max(0.02, fraction)))
                .stroke(fraction >= 0.85 ? Color.need : Color.ink, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: size, height: size)
    }
}

/// A model company's own mark in one color; its first letter when there is none.
struct ProviderLogo: View {
    var maker: String
    var size: CGFloat = 16

    var body: some View {
        Group {
            if let name = ModelName.logos[maker] {
                Image(name).renderingMode(.template).resizable().scaledToFit()
            } else {
                Text(String(maker.prefix(1)).uppercased())
                    .font(.system(size: size * 0.6, weight: .bold))
                    .frame(width: size, height: size)
                    .background(Circle().strokeBorder(Color.ink.opacity(0.35), lineWidth: 1))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
