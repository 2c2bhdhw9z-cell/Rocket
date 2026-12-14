import SwiftUI
import RocketCore

// Rocket's shared look (docs/DESIGN.md): black page, grey grouped cards with a hairline edge, glass circles and
// pills at the top, solid capsule buttons, plain outline icons. The only colour of its own is the Rocket mark.

/// Rocket's own colours: the pink of the app icon's play button, used only for the mark and its tiles.
enum Brand {
    static let pink = Color(red: 1.0, green: 0.40, blue: 0.60)
    static let pinkDeep = Color(red: 0.85, green: 0.27, blue: 0.48)
    static let window = Color(red: 0.17, green: 0.09, blue: 0.15)
    static let flameTop = Color(red: 1.0, green: 0.77, blue: 0.30)
    static let flameTip = Color(red: 1.0, green: 0.48, blue: 0.24)
}

/// Rocket's mark, drawn in code: a small rocket taking off, in the icon's pink, with a warm flame.
struct RocketMark: View {
    var size: CGFloat = 48
    var tilt: Double = 38

    var body: some View {
        ZStack {
            RocketPart(part: .flame).fill(LinearGradient(colors: [Brand.flameTop, Brand.flameTip], startPoint: .top, endPoint: .bottom))
            RocketPart(part: .fins).fill(Brand.pinkDeep)
            RocketPart(part: .body).fill(Brand.pink)
            RocketPart(part: .window).fill(Color.white)
            RocketPart(part: .windowInner).fill(Brand.window)
        }
        .frame(width: size, height: size)
        .rotationEffect(.degrees(tilt))
        .accessibilityHidden(true)
    }
}

/// The pieces of the mark on a 100 × 100 grid, scaled to the frame.
private struct RocketPart: Shape {
    enum Part { case body, fins, flame, window, windowInner }
    var part: Part

    func path(in r: CGRect) -> Path {
        let s = min(r.width, r.height) / 100
        let ox = r.midX - 50 * s, oy = r.midY - 50 * s
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ox + x * s, y: oy + y * s) }
        func circle(_ cx: CGFloat, _ cy: CGFloat, _ d: CGFloat) -> CGRect {
            CGRect(x: ox + (cx - d / 2) * s, y: oy + (cy - d / 2) * s, width: d * s, height: d * s)
        }
        var path = Path()
        switch part {
        case .body:
            path.move(to: p(50, 4))
            path.addCurve(to: p(66, 44), control1: p(61, 13), control2: p(66, 28))
            path.addLine(to: p(66, 70))
            path.addQuadCurve(to: p(61, 75), control: p(66, 75))
            path.addLine(to: p(39, 75))
            path.addQuadCurve(to: p(34, 70), control: p(34, 75))
            path.addLine(to: p(34, 44))
            path.addCurve(to: p(50, 4), control1: p(34, 28), control2: p(39, 13))
            path.closeSubpath()
        case .fins:
            path.move(to: p(34, 50))
            path.addLine(to: p(21, 63))
            path.addQuadCurve(to: p(19, 68), control: p(19, 65))
            path.addLine(to: p(19, 80))
            path.addLine(to: p(34, 72))
            path.closeSubpath()
            path.move(to: p(66, 50))
            path.addLine(to: p(79, 63))
            path.addQuadCurve(to: p(81, 68), control: p(81, 65))
            path.addLine(to: p(81, 80))
            path.addLine(to: p(66, 72))
            path.closeSubpath()
        case .flame:
            path.move(to: p(40, 76))
            path.addQuadCurve(to: p(50, 98), control: p(40, 90))
            path.addQuadCurve(to: p(60, 76), control: p(60, 90))
            path.closeSubpath()
        case .window:
            path.addEllipse(in: circle(50, 39, 18))
        case .windowInner:
            path.addEllipse(in: circle(50, 39, 11))
        }
        return path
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
