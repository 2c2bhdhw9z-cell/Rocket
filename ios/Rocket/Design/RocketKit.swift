import SwiftUI
import RocketCore

// Rocket's shared look (docs/DESIGN.md): black page, grey grouped cards with a hairline edge, glass circles and
// pills at the top, solid capsule buttons, plain outline icons.

/// The pink of the app icon's play button: the lit tile in empty states.
enum Brand {
    static let pink = Color(red: 1.0, green: 0.40, blue: 0.60)
}

/// Rocket's logo: a pink rocket climbing out of a dotted flight path (the same dotted path as on the app
/// icon), with a soft glow. Drawn in code on a 100 × 100 grid, so it's sharp at any size. With `animated`
/// it hovers gently along its path and the trail shimmers (still when Reduce Motion is on).
struct RocketMark: View {
    var size: CGFloat = 64
    var animated = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if animated && !reduceMotion {
                TimelineView(.animation(minimumInterval: 1.0 / 30)) { tl in
                    drawing(t: tl.date.timeIntervalSinceReferenceDate)
                }
            } else {
                drawing(t: nil)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private func drawing(t: Double?) -> some View {
        let dark = scheme == .dark
        return Canvas { ctx, sz in RocketMarkArt.draw(&ctx, size: sz, dark: dark, t: t) }
    }
}

/// The logo's shapes and colours (checked as a picture before going in: docs/rocket-logo.png).
private enum RocketMarkArt {
    static let nose = Color(red: 1.0, green: 0.608, blue: 0.753)      // #FF9BC0
    static let tail = Color(red: 0.941, green: 0.271, blue: 0.498)    // #F0457F
    static let finTop = Color(red: 0.761, green: 0.204, blue: 0.443)  // #C23471
    static let finEnd = Color(red: 0.557, green: 0.137, blue: 0.345)  // #8E2358
    static let nozzle = Color(red: 0.431, green: 0.114, blue: 0.278)  // #6E1D47
    static let glow = Color(red: 1.0, green: 0.31, blue: 0.545)       // #FF4F8B
    static let shade = Color(red: 60 / 255, green: 0, blue: 30 / 255)

    static func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    /// The rocket in its own units: nose up, centre at (0, 0), window cut out.
    static var body: Path {
        var p = Path()
        p.move(to: pt(0, -28))
        p.addCurve(to: pt(11, -3), control1: pt(7, -24), control2: pt(11, -14))
        p.addLine(to: pt(11, 13))
        p.addCurve(to: pt(5.5, 19.5), control1: pt(11, 17), control2: pt(8.5, 19.5))
        p.addLine(to: pt(-5.5, 19.5))
        p.addCurve(to: pt(-11, 13), control1: pt(-8.5, 19.5), control2: pt(-11, 17))
        p.addLine(to: pt(-11, -3))
        p.addCurve(to: pt(0, -28), control1: pt(-11, -14), control2: pt(-7, -24))
        p.closeSubpath()
        p.addEllipse(in: circle(0, -7, 4.9))
        return p
    }

    static func fin(_ s: CGFloat) -> Path {
        var p = Path()
        p.move(to: pt(10.6 * s, 1))
        p.addCurve(to: pt(20 * s, 16), control1: pt(15.5 * s, 4), control2: pt(20 * s, 9))
        p.addLine(to: pt(20 * s, 22.5))
        p.addCurve(to: pt(17 * s, 23.8), control1: pt(20 * s, 24.3), control2: pt(18.3 * s, 24.8))
        p.addLine(to: pt(10.6 * s, 18.6))
        p.closeSubpath()
        return p
    }

    static var nozzlePath: Path {
        var p = Path()
        p.move(to: pt(-5.2, 19)); p.addLine(to: pt(5.2, 19)); p.addLine(to: pt(6.6, 24.2)); p.addLine(to: pt(-6.6, 24.2))
        p.closeSubpath()
        return p
    }

    static var ring: Path {
        var p = Path()
        p.addEllipse(in: circle(0, -7, 6.4))
        p.addEllipse(in: circle(0, -7, 4.9))
        return p
    }

    static func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> CGRect { CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r) }

    static func draw(_ ctx: inout GraphicsContext, size: CGSize, dark: Bool, t: Double?) {
        var c = ctx
        let unit = min(size.width, size.height) / 100
        c.translateBy(x: (size.width - 100 * unit) / 2, y: (size.height - 100 * unit) / 2)
        c.scaleBy(x: unit, y: unit)

        let angle = CGFloat.pi / 4
        var hover: CGFloat = 0
        if let t { hover = CGFloat(sin(t * 2 * Double.pi / 3.2) * 1.4) }
        let cx: CGFloat = 58 + hover * sin(angle)
        let cy: CGFloat = 40 - hover * cos(angle)
        let k: CGFloat = 0.92
        let place = CGAffineTransform(translationX: cx, y: cy).rotated(by: angle).scaledBy(x: k, y: k)
        func T(_ p: CGPoint) -> CGPoint { p.applying(place) }

        // Glow: a soft pink haze behind the rocket.
        let a: Double = dark ? 0.30 : 0.16
        let haze = Gradient(stops: [
            .init(color: glow.opacity(a), location: 0), .init(color: glow.opacity(a * 0.78), location: 0.25),
            .init(color: glow.opacity(a * 0.37), location: 0.5), .init(color: glow.opacity(a * 0.1), location: 0.75),
            .init(color: glow.opacity(0), location: 1),
        ])
        c.fill(Path(ellipseIn: circle(cx, cy, 48)), with: .radialGradient(haze, center: pt(cx, cy), startRadius: 0, endRadius: 48))

        // The dotted flight path, curving up into the rocket.
        let p0 = T(pt(0, 32)), p1 = T(pt(0, 52)), p2 = pt(7, 74)
        let dot = dark ? Color.white : Color(red: 28 / 255, green: 28 / 255, blue: 30 / 255)
        for i in 0..<7 {
            let u = CGFloat(i) / 6, m = 1 - u
            let w0: CGFloat = m * m, w1: CGFloat = 2 * m * u, w2: CGFloat = u * u
            let x: CGFloat = w0 * p0.x + w1 * p1.x + w2 * p2.x
            let y: CGFloat = w0 * p0.y + w1 * p1.y + w2 * p2.y
            var shimmer: Double = 1
            if let t {
                let phase: Double = t / 1.8 - Double(i) * 0.18
                shimmer = 0.75 + 0.25 * cos(2 * Double.pi * phase)
            }
            let fade: Double = 0.95 - Double(i) * 0.13
            c.fill(Path(ellipseIn: circle(x, y, 2.1)), with: .color(dot.opacity(fade * shimmer)))
        }

        // The rocket, drawn in its own units.
        var r = c
        r.concatenate(place)
        let finShade = GraphicsContext.Shading.linearGradient(Gradient(colors: [finTop, finEnd]), startPoint: pt(0, 0), endPoint: pt(0, 24))
        r.fill(fin(-1), with: finShade)
        r.fill(fin(1), with: finShade)
        r.fill(nozzlePath, with: .color(nozzle))
        let eo = FillStyle(eoFill: true)
        r.fill(body, with: .linearGradient(Gradient(colors: [nose, tail]), startPoint: pt(0, -28), endPoint: pt(0, 19.5)), style: eo)
        var right = r
        right.clip(to: Path(CGRect(x: 0, y: -40, width: 40, height: 80)))
        right.fill(body, with: .color(shade.opacity(0.16)), style: eo)
        r.fill(ring, with: .color(.white.opacity(0.9)), style: eo)
    }
}

/// Your GitHub picture in a circle (a plain person glyph until it loads, or with no picture).
struct AvatarImage: View {
    var user: GitHubUser?
    var size: CGFloat = 40

    var body: some View {
        ZStack {
            Circle().fill(Color.primary.opacity(0.1))
            Image(systemName: "person.fill")
                .font(.system(size: size * 0.42, weight: .medium))
                .foregroundStyle(.secondary)
            if let s = user?.avatarUrl, let url = URL(string: s) {
                AsyncImage(url: url) { phase in
                    if let image = phase.image { image.resizable().scaledToFill() }
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}

/// Top-left on every main tab: your picture in a glass circle. Tap it for Settings.
struct AvatarButton: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Button { model.settingsOpen = true } label: {
            AvatarImage(user: model.user, size: 38)
                .frame(width: 46, height: 46)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .rocketGlass(Circle())
        .accessibilityLabel("Settings")
        .accessibilityIdentifier("settingsButton")
    }
}

/// The top of a main tab: your picture on the left, the tab's own buttons on the right, and its large title.
struct TabTopBar<Trailing: View>: View {
    var title: String?
    var trailing: () -> Trailing
    @Environment(\.colorScheme) private var scheme
    @Environment(Appearance.self) private var appearance

    init(title: String? = nil, @ViewBuilder trailing: @escaping () -> Trailing) {
        self.title = title
        self.trailing = trailing
    }

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                AvatarButton()
                Spacer(minLength: 0)
                trailing()
            }
            if let title {
                Text(title).tkFont(34, weight: .bold).foregroundStyle(t.text)
                    .padding(.leading, 4)
                    .accessibilityAddTraits(.isHeader)
            }
        }
        .padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 8)
    }
}

extension TabTopBar where Trailing == EmptyView {
    init(title: String? = nil) { self.init(title: title) { EmptyView() } }
}

extension View {
    /// Pins a tab's top bar above its scroll view; the content fades softly under it.
    func tabHeader<H: View>(_ header: H) -> some View {
        self
            .scrollEdgeEffectStyle(.soft, for: .top)
            .safeAreaBar(edge: .top, spacing: 0) { header }
            .toolbar(.hidden, for: .navigationBar)
    }
}

/// Whether grouped cards sit on a sheet (Settings) or on the black page (Connectors), so they pick the right grey.
private struct OnSheetKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var rkOnSheet: Bool {
        get { self[OnSheetKey.self] }
        set { self[OnSheetKey.self] = newValue }
    }
}

/// A rounded group of rows (Settings, Connectors).
struct RKGroup<Content: View>: View {
    @ViewBuilder var content: () -> Content
    @Environment(\.colorScheme) private var scheme
    @Environment(Appearance.self) private var appearance
    @Environment(\.rkOnSheet) private var onSheet

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        VStack(spacing: 0) { content() }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(onSheet ? t.raised : t.surface))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(t.hairline, lineWidth: 0.5))
    }
}

/// One row: an outline icon (or a logo), the title with an optional line under it, a value and a chevron.
struct RKRow: View {
    var icon: String? = nil
    /// A logo from the asset catalogue (drawn in the text colour), used instead of `icon`.
    var logo: String? = nil
    var title: String
    var subtitle: String? = nil
    var value: String? = nil
    var valueColor: Color? = nil
    var titleColor: Color? = nil
    enum Accessory { case chevron, external, plain }
    var accessory: Accessory = .chevron
    @Environment(\.colorScheme) private var scheme
    @Environment(Appearance.self) private var appearance

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        HStack(spacing: 14) {
            if let logo {
                Image(logo).renderingMode(.template).resizable().scaledToFit()
                    .frame(width: 20, height: 20).foregroundStyle(t.text).frame(width: 26)
            } else if let icon {
                Image(systemName: icon).font(.system(size: 18, weight: .regular)).foregroundStyle(titleColor ?? t.text)
                    .frame(width: 26)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).tkFont(17).foregroundStyle(titleColor ?? t.text).lineLimit(1)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle).tkFont(13).foregroundStyle(t.secondary).lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            if let value, !value.isEmpty {
                Text(value).tkFont(15).foregroundStyle(valueColor ?? t.secondary).lineLimit(1)
            }
            switch accessory {
            case .chevron: Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(t.tertiary)
            case .external: Image(systemName: "arrow.up.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(t.tertiary)
            case .plain: EmptyView()
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 6)
        .frame(minHeight: 54)
        .contentShape(Rectangle())
    }
}

/// The hairline between rows, starting under the text (not under the icon).
struct RKDivider: View {
    var inset: CGFloat = 56
    @Environment(\.colorScheme) private var scheme
    @Environment(Appearance.self) private var appearance

    var body: some View {
        Rectangle().fill(TK(scheme: scheme, appearance: appearance).hairline).frame(height: 0.5).padding(.leading, inset)
    }
}

/// A small grey line under a group.
struct RKFootnote: View {
    var text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).tkFont(13).foregroundStyle(.secondary)
            .padding(.horizontal, 6).padding(.top, 2)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A row of rounded tiles with the middle one lit (the reference apps' empty-state picture).
struct TileRow: View {
    var icons: [String]
    @Environment(\.colorScheme) private var scheme
    @Environment(Appearance.self) private var appearance

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        let mid = icons.count / 2
        HStack(spacing: 10) {
            ForEach(Array(icons.enumerated()), id: \.offset) { i, name in
                let away = abs(i - mid)
                Image(systemName: name)
                    .font(.system(size: 24, weight: .regular))
                    .foregroundStyle(i == mid ? Color.white : t.text.opacity(away == 1 ? 0.7 : 0.35))
                    .frame(width: 58, height: 58)
                    .background(RoundedRectangle(cornerRadius: 17, style: .continuous)
                        .fill(i == mid ? Brand.pink : t.text.opacity(away == 1 ? 0.09 : 0.05)))
                    .opacity(away >= 2 ? 0.55 : 1)
            }
        }
        .accessibilityHidden(true)
    }
}

/// An empty tab: the tile row, a title, one line and its buttons.
struct RKEmptyState<Actions: View>: View {
    var icons: [String]
    var title: String
    var text: String
    var actions: () -> Actions
    @Environment(\.colorScheme) private var scheme
    @Environment(Appearance.self) private var appearance

    init(icons: [String], title: String, text: String, @ViewBuilder actions: @escaping () -> Actions) {
        self.icons = icons; self.title = title; self.text = text; self.actions = actions
    }

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        VStack(spacing: 12) {
            TileRow(icons: icons).padding(.bottom, 10)
            Text(title).tkFont(20, weight: .semibold).foregroundStyle(t.text).multilineTextAlignment(.center)
            Text(text).tkFont(15).foregroundStyle(t.secondary).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 320)
            actions().padding(.top, 8)
        }
        .padding(.horizontal, 24)
    }
}

/// A capsule button that sizes to its text (Create a project, Continue…).
struct CompactCapsuleStyle: ButtonStyle {
    var prominent = true
    @Environment(\.isEnabled) private var isEnabled
    @Environment(Appearance.self) private var appearance

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .tkFont(16, weight: .semibold)
            .lineLimit(1)
            .padding(.horizontal, 22)
            .frame(minHeight: 46)
            .foregroundStyle(prominent ? appearance.onAccent : Color.primary)
            .background(Capsule().fill(prominent ? AnyShapeStyle(Color.primary) : AnyShapeStyle(Color.primary.opacity(0.1))))
            .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.4)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.18), value: configuration.isPressed)
            .contentShape(Capsule())
    }
}

/// Top-right on Home: the fuel left on your OneProvider key, in glass. Tap it for Settings.
struct FuelPill: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let fuel = model.prepaidFuel
        if let left = fuel.lastSeen {
            let low = (fuel.fraction ?? 1) <= 0.1
            Button { model.settingsOpen = true } label: {
                HStack(spacing: 7) {
                    Image(systemName: "fuelpump.fill").font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(low ? Color.orange : Color.secondary)
                    Text(String(format: "$%.2f", left)).tkFont(15, weight: .semibold).monospacedDigit()
                        .foregroundStyle(low ? Color.orange : Color.primary)
                }
                .padding(.horizontal, 15).frame(height: 46)
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .rocketGlass(Capsule())
            .accessibilityLabel(String(format: "Fuel left: %.2f dollars", left))
        }
    }
}

/// The fuel card (Settings and AI models): what's left, the bar, this month's spending and Add fuel.
struct FuelCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @Environment(Appearance.self) private var appearance
    @Environment(\.rkOnSheet) private var onSheet
    @Environment(\.openURL) private var openURL

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        let fuel = model.prepaidFuel
        VStack(alignment: .leading, spacing: 12) {
            Text("Fuel").tkFont(15, weight: .semibold).foregroundStyle(t.secondary)
            if let left = fuel.lastSeen {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(String(format: "$%.2f", left)).tkFont(40, weight: .bold).monospacedDigit().foregroundStyle(t.text)
                    Text(fuel.afterTopUp.map { String(format: "left of $%.2f", $0) } ?? "left").tkFont(15).foregroundStyle(t.secondary)
                }
                if let f = fuel.fraction {
                    FuelBar(fraction: f, tint: f <= 0.1 ? .orange : t.text, height: 6)
                }
            } else {
                Text("Your OneProvider balance shows here once Rocket can read it.").tkFont(15).foregroundStyle(t.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(alignment: .center) {
                Text(String(format: "$%.2f spent this month", model.spentThisMonth)).tkFont(13).foregroundStyle(t.secondary).monospacedDigit()
                Spacer(minLength: 8)
                Button("Add fuel") { if let u = URL(string: "https://oneprovider.dev") { openURL(u) } }
                    .buttonStyle(CompactCapsuleStyle(prominent: true))
            }
            .padding(.top, 2)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(onSheet ? t.raised : t.surface))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(t.hairline, lineWidth: 0.5))
        .accessibilityElement(children: .combine)
    }
}
