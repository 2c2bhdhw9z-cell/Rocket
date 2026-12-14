import SwiftUI
import RocketCore

/// Rocket's design tokens (docs/design-refs/freemilk/DESIGN_SPEC.md). Dark is the reference look.
struct TK {
    let scheme: ColorScheme
    let appearance: Appearance

    var dark: Bool { scheme == .dark }
    var page: Color {
        switch appearance.theme {
        case .softMatcha, .warmPaper: return appearance.palette.background
        default: return dark ? .black : Color(red: 0.945, green: 0.945, blue: 0.937)
        }
    }
    var surface: Color {
        switch appearance.theme {
        case .softMatcha, .warmPaper: return appearance.palette.surface
        // Cards on the black page: the same grey as the reference apps' grouped rows, so they read as cards.
        default: return dark ? Color(red: 0.11, green: 0.11, blue: 0.118) : .white
        }
    }
    var raised: Color { dark ? Color(white: 0.176) : .white }
    var sheet: Color { dark ? Color(white: 0.137) : Color(red: 0.965, green: 0.965, blue: 0.97) }
    var hairline: Color { dark ? .white.opacity(0.07) : .black.opacity(0.06) }
    var text: Color { appearance.theme == .softMatcha || appearance.theme == .warmPaper ? appearance.palette.text : (dark ? Color(white: 0.93) : Color(white: 0.07)) }
    var secondary: Color { text.opacity(0.55) }
    var tertiary: Color { text.opacity(0.36) }
    static let done = Color(red: 0.30, green: 0.85, blue: 0.39)
    static let added = Color(red: 0.30, green: 0.85, blue: 0.39)
    static let removed = Color(red: 0.90, green: 0.28, blue: 0.30)
}


extension View {
    /// The page colour behind a whole screen.
    func tkPage() -> some View { modifier(TKPage()) }
}

/// Form sheets: a solid grouped background so the screen underneath never shows through a partial-height sheet.
extension View {
    func tkOpaqueSheet() -> some View { presentationBackground(Color(uiColor: .systemGroupedBackground)) }
}

struct TKPage: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    @Environment(Appearance.self) private var appearance
    func body(content: Content) -> some View {
        content.background(TK(scheme: scheme, appearance: appearance).page.ignoresSafeArea())
    }
}

/// Reads the tokens for the current scheme.
struct WithTK<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(Appearance.self) private var appearance
    @ViewBuilder var content: (TK) -> Content
    var body: some View { content(TK(scheme: scheme, appearance: appearance)) }
}

/// A 44 pt glass circle with an SF Symbol (back, close, globe, menu…).
struct GlassCircle: View {
    var systemName: String
    var accentGlyph = false
    var size: CGFloat = 44
    var label: String
    var action: () -> Void
    @Environment(Appearance.self) private var appearance

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size * 0.38, weight: .semibold))
                .foregroundStyle(accentGlyph ? appearance.accentColor : Color.primary)
                .frame(width: size, height: size)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: Circle())
        .accessibilityLabel(label)
    }
}

/// A glass pill with optional icon and text (top-right controls, Sign out, branch).
struct GlassPill<Label: View>: View {
    var action: () -> Void
    @ViewBuilder var label: () -> Label

    var body: some View {
        Button(action: action) {
            label()
                .tkFont(16, weight: .semibold)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: Capsule())
    }
}

/// The accent pill (New, More Ideas, Set): accent fill, text black or white by contrast.
struct AccentPillStyle: ButtonStyle {
    @Environment(Appearance.self) private var appearance
    @Environment(\.isEnabled) private var isEnabled
    var height: CGFloat = 46

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .tkFont(16, weight: .semibold)
            .padding(.horizontal, 20)
            .frame(minHeight: height)
            .foregroundStyle(appearance.onAccent)
            .background(Capsule().fill(appearance.accentColor.opacity(isEnabled ? 1 : 0.3)))
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.snappy(duration: 0.18), value: configuration.isPressed)
            .sensoryFeedback(.impact(weight: .light), trigger: configuration.isPressed) { _, p in p }
    }
}

/// A rounded settings-style row container on a sheet (radius 22).
struct TKRow<Content: View>: View {
    var radius: CGFloat = 22
    var minHeight: CGFloat = 56
    @ViewBuilder var content: () -> Content
    @Environment(\.colorScheme) private var scheme
    @Environment(Appearance.self) private var appearance

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        content()
            .padding(.horizontal, 18).padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(t.raised))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(t.hairline))
    }
}

/// Small caps section header (PROJECT, MCP SERVERS…).
struct TKCaps: View {
    var text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text.uppercased()).tkFont(13, weight: .regular).foregroundStyle(.secondary)
            .padding(.leading, 4).padding(.top, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Rocket's fuel gauge: a flat, open arc in the accent colour showing fuel left. No vessels, no glass.
struct FuelArc: View {
    var fraction: Double            // fuel left, 0...1
    var size: CGFloat = 56
    var lineWidth: CGFloat = 5
    var tint: Color
    var showsPercent = true

    var body: some View {
        let f = min(1, max(0, fraction))
        ZStack {
            Circle().trim(from: 0, to: 0.75)
                .stroke(Color.primary.opacity(0.12), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(135))
            Circle().trim(from: 0, to: 0.75 * max(0.01, f))
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(135))
            if showsPercent {
                Text("\(Int((f * 100).rounded()))%")
                    .font(.system(size: size * 0.24, weight: .semibold)).monospacedDigit()
                    .foregroundStyle(.primary)
            }
        }
        .frame(width: size, height: size)
        .animation(.smooth, value: f)
        .accessibilityHidden(true)
    }
}

/// A thin flat bar version for tight spots.
struct FuelBar: View {
    var fraction: Double
    var tint: Color
    var height: CGFloat = 4
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.12))
                Capsule().fill(tint).frame(width: max(height, g.size.width * min(1, max(0, fraction))))
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// The context meter ring: how much of the selected model's context window this chat uses.
struct ContextRing: View {
    var fraction: Double
    var size: CGFloat = 22
    var lineWidth: CGFloat = 2.5
    @Environment(Appearance.self) private var appearance

    var body: some View {
        ZStack {
            Circle().inset(by: lineWidth / 2).stroke(Color.primary.opacity(0.15), lineWidth: lineWidth)
            Circle().inset(by: lineWidth / 2).trim(from: 0, to: min(1, max(0.02, fraction)))
                .stroke(fraction >= 0.85 ? Color.orange : appearance.accentColor, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: size, height: size)
    }
}

/// A model company's monochrome mark, tinted with the text colour; a monogram for one with no mark.
struct ProviderLogo: View {
    var maker: String
    var size: CGFloat = 16

    var body: some View {
        Group {
            if let name = ModelName.logos[maker] {
                Image(name).renderingMode(.template).resizable().scaledToFit()
            } else {
                Text(String(maker.prefix(1)).uppercased())
                    .font(.system(size: size * 0.6, weight: .bold, design: .rounded))
                    .frame(width: size, height: size)
                    .background(Circle().strokeBorder(Color.primary.opacity(0.35), lineWidth: 1))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
