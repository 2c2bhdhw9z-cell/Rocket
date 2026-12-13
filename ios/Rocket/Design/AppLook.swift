import SwiftUI
import RocketCore

/// Each app gets its own colour (picked from its slug), used for its preview, bubbles and progress.
enum AppTint {
    private static let light = ["#2F6B4F", "#D9532B", "#2457D6", "#B07A0C", "#3D4250", "#9A3D6E", "#0F7C86"]
    private static let dark = ["#5FB58A", "#FF7A4D", "#6B93FF", "#E6AE33", "#A9AFBF", "#E07AB0", "#3FC1CC"]

    static func index(_ slug: String) -> Int {
        var h: UInt32 = 5381
        for b in slug.utf8 { h = (h &* 33) &+ UInt32(b) }
        return Int(h % UInt32(light.count))
    }

    /// The app's colour: deeper in light mode, brighter in dark mode.
    static func color(_ slug: String) -> Color {
        let i = index(slug)
        let l = RGB(hex: light[i])!, d = RGB(hex: dark[i])!
        return Color(uiColor: UIColor { $0.userInterfaceStyle == .dark
            ? UIColor(red: d.r, green: d.g, blue: d.b, alpha: 1) : UIColor(red: l.r, green: l.g, blue: l.b, alpha: 1) })
    }

    /// The deeper shade in both modes, for filled surfaces with white text (chat bubbles).
    static func fill(_ slug: String) -> Color { Color(RGB(hex: light[index(slug)])!) }
}

/// An app's preview. Rocket has no screenshot of a built app yet, so this is a plain card in the
/// app's colour with its name.
struct AppPreview: View {
    var project: Project
    var radius: CGFloat = 22
    var nameSize: CGFloat = 22

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        ZStack(alignment: .bottomLeading) {
            shape.fill(AppTint.fill(project.slug))
            Text(project.name)
                .font(.system(size: nameSize, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(3).minimumScaleFactor(0.7)
                .padding(nameSize * 0.7)
        }
        .clipShape(shape)
        .accessibilityHidden(true)
    }
}

/// A small square thumbnail of the app (its initial on its colour).
struct AppThumb: View {
    var project: Project
    var size: CGFloat = 34

    var body: some View {
        Text(String(project.name.prefix(1)).uppercased())
            .font(.system(size: size * 0.46, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous).fill(AppTint.fill(project.slug)))
            .accessibilityHidden(true)
    }
}

/// A white card on the page (dark: a near-black card with a hairline).
struct CardSurface: ViewModifier {
    var radius: CGFloat = 26
    @Environment(\.colorScheme) private var scheme
    @Environment(Appearance.self) private var appearance

    func body(content: Content) -> some View {
        let t = TK(scheme: scheme, appearance: appearance)
        content
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(t.surface))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(t.hairline))
            .shadow(color: .black.opacity(t.dark ? 0 : 0.05), radius: 12, y: 4)
    }
}

extension View {
    func cardSurface(radius: CGFloat = 26) -> some View { modifier(CardSurface(radius: radius)) }
}

/// Step marks for checklists: done, working, not started.
struct StepMark: View {
    enum Kind { case done, working, todo }
    var state: Kind
    var tint: Color
    var size: CGFloat = 18

    var body: some View {
        switch state {
        case .done:
            Image(systemName: "checkmark").font(.system(size: size * 0.55, weight: .heavy)).foregroundStyle(.white)
                .frame(width: size, height: size).background(Circle().fill(tint))
        case .working:
            ProgressView().controlSize(.small).tint(tint).frame(width: size, height: size)
        case .todo:
            Circle().strokeBorder(Color.secondary.opacity(0.5), lineWidth: 1.6).frame(width: size, height: size)
        }
    }
}

/// Progress in segments, one per step; the step in progress is half filled.
struct SegmentBar: View {
    var parts: [Double]
    var tint: Color

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(parts.enumerated()), id: \.offset) { _, p in
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.primary.opacity(0.08))
                        Capsule().fill(tint).frame(width: g.size.width * p)
                    }
                }
                .frame(height: 6)
            }
        }
        .accessibilityHidden(true)
    }
}

/// "BUILDING" style label with a dot.
struct StatusLabel: View {
    var text: String
    var tint: Color

    var body: some View {
        HStack(spacing: 7) {
            Circle().fill(tint).frame(width: 8, height: 8)
                .background(Circle().fill(tint.opacity(0.22)).frame(width: 16, height: 16))
            Text(text.uppercased()).font(.system(size: 12, weight: .bold)).kerning(0.3).foregroundStyle(tint)
        }
    }
}

/// How long ago, short.
func shortAgo(_ d: Date) -> String {
    let s = max(0, Date().timeIntervalSince(d))
    if s < 60 { return "just now" }
    if s < 3600 { return "\(Int(s / 60))m ago" }
    if s < 86400 { return "\(Int(s / 3600))h ago" }
    if s < 7 * 86400 { return "\(Int(s / 86400))d ago" }
    return "\(Int(s / (7 * 86400)))w ago"
}
