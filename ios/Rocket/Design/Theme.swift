import SwiftUI
import UIKit
import RocketCore

// Rocket's colors, buttons and themes (docs/DESIGN.md). Dark is the look; every color also has a light value.

extension Color {
    init(_ rgb: RGB) { self.init(.sRGB, red: rgb.r, green: rgb.g, blue: rgb.b, opacity: 1) }

    fileprivate init(dark: UInt32, light: UInt32) {
        func ui(_ h: UInt32) -> UIColor {
            UIColor(red: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: 1)
        }
        let d = ui(dark), l = ui(light)
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? d : l })
    }

    /// The page behind everything.
    static let ground = Color(dark: 0x0A0A0C, light: 0xF6F5F3)
    /// Bubbles, cards and groups on the page.
    static let card = Color(dark: 0x1B1B1E, light: 0xFFFFFF)
    /// Buttons and wells inside a card.
    static let raised = Color(dark: 0x28282C, light: 0xECEBE8)
    /// A sheet, and the groups on it.
    static let sheet = Color(dark: 0x151518, light: 0xF1F0ED)
    static let sheetCard = Color(dark: 0x212125, light: 0xFFFFFF)
    /// Words: main, quieter, quietest.
    static let ink = Color(dark: 0xF4F3F1, light: 0x17171A)
    static let soft = Color(dark: 0xA3A2A9, light: 0x64636A)
    static let faint = Color(dark: 0x85848D, light: 0x7A7982)
    /// Words on an ink-filled button.
    static let onInk = Color(dark: 0x111111, light: 0xFFFFFF)
    /// The three states: a question is open, finished, didn't work.
    static let need = Color(dark: 0xE3A23C, light: 0x95600A)
    static let good = Color(dark: 0x5DBD80, light: 0x21794A)
    static let bad = Color(dark: 0xF2695F, light: 0xC2372E)
    static let line = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.075) : UIColor(white: 0, alpha: 0.08) })
}

/// The one color in the app: your messages and small highlights.
enum Accent: String, CaseIterable, Identifiable {
    case flare, ember, orbit
    var id: String { rawValue }

    var name: String { rawValue.capitalized }

    var about: String {
        switch self {
        case .flare: return "Rocket pink"
        case .ember: return "Engine orange"
        case .orbit: return "Night-sky blue"
        }
    }

    var color: Color {
        switch self {
        case .flare: return Color(dark: 0xFF6B93, light: 0xCC2F5E)
        case .ember: return Color(dark: 0xFF8257, light: 0xBE4A1B)
        case .orbit: return Color(dark: 0x7FB0FF, light: 0x2B62C4)
        }
    }

    /// Behind your own messages.
    var bubble: Color {
        switch self {
        case .flare: return Color(dark: 0x651C38, light: 0xFAD6E1)
        case .ember: return Color(dark: 0x66280F, light: 0xFBDCCD)
        case .orbit: return Color(dark: 0x1D3D70, light: 0xD6E4FC)
        }
    }
}

/// The theme (System, Dark, Light) and the accent. Main buttons are always ink, never the accent.
@Observable
final class Appearance {
    var theme: ThemeChoice = .dark
    var accent = Accent(rawValue: UserDefaults.standard.string(forKey: "accent") ?? "") ?? .flare {
        didSet { UserDefaults.standard.set(accent.rawValue, forKey: "accent") }
    }

    /// Nil follows the iPhone. The two older light themes are Light now.
    var scheme: ColorScheme? {
        // The pictures of every screen ask for one or the other.
        switch LaunchOptions.appearance {
        case "dark": return .dark
        case "light": return .light
        default: break
        }
        switch theme {
        case .system: return nil
        case .dark: return .dark
        case .light, .softMatcha, .warmPaper: return .light
        }
    }

    var highlight: Color { accent.color }
    var bubble: Color { accent.bubble }
    /// The fill of main buttons and marks, and the words on it.
    var accentColor: Color { .ink }
    var onAccent: Color { .onInk }
    var accentText: Color { .ink }
}

/// A small give when pressed, for anything you tap.
struct Press: ButtonStyle {
    var scale: CGFloat = 0.95
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(configuration.isPressed ? .easeOut(duration: 0.12) : .spring(response: 0.4, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

/// The main button: an ink capsule across the width.
struct AccentButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    var enabled: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        let on = enabled && isEnabled
        configuration.label
            .tkFont(17, weight: .semibold)
            .labelStyle(ButtonLabel())
            .lineLimit(1).minimumScaleFactor(0.75)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, minHeight: 54)
            .foregroundStyle(on ? Color.onInk : Color.faint)
            .background(Capsule().fill(on ? Color.ink : Color.ink.opacity(0.1)))
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.35, dampingFraction: 0.65), value: configuration.isPressed)
            .sensoryFeedback(.impact(weight: .light), trigger: configuration.isPressed) { _, pressed in pressed && on }
    }
}

/// The second choice: a soft capsule across the width.
struct SecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    var tint: Color = .ink

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .tkFont(17, weight: .semibold)
            .labelStyle(ButtonLabel())
            .lineLimit(1).minimumScaleFactor(0.75)
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity, minHeight: 54)
            .foregroundStyle(isEnabled ? tint : Color.faint)
            .background(Capsule().fill(Color.ink.opacity(0.1)))
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.35, dampingFraction: 0.65), value: configuration.isPressed)
    }
}

/// The quietest choice: words only, across the width.
struct TextButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    var tint: Color = .soft
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .tkFont(16, weight: .medium)
            .lineLimit(1).minimumScaleFactor(0.75)
            .frame(maxWidth: .infinity, minHeight: 48)
            .foregroundStyle(tint.opacity(isEnabled ? (configuration.isPressed ? 0.6 : 1) : 0.5))
            .contentShape(Rectangle())
    }
}

/// A small capsule that sizes to its words (Paste, Compact, Publish).
struct PillButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    var prominent = false
    var height: CGFloat = 38

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .tkFont(15, weight: .semibold)
            .labelStyle(ButtonLabel(spacing: 6))
            .lineLimit(1)
            .padding(.horizontal, height * 0.42)
            .frame(minHeight: height)
            .foregroundStyle(!isEnabled ? Color.faint : prominent ? Color.onInk : Color.ink)
            .background(Capsule().fill(prominent && isEnabled ? Color.ink : Color.ink.opacity(isEnabled ? 0.1 : 0.06)))
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.spring(response: 0.35, dampingFraction: 0.65), value: configuration.isPressed)
    }
}

/// A capsule that sizes to its words, a size up from the pill.
struct CompactCapsuleStyle: ButtonStyle {
    var prominent = true
    var height: CGFloat = 46
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .tkFont(16, weight: .semibold)
            .labelStyle(ButtonLabel())
            .lineLimit(1)
            .padding(.horizontal, 20)
            .frame(minHeight: height)
            .foregroundStyle(prominent ? Color.onInk : Color.ink)
            .background(Capsule().fill(prominent ? Color.ink : Color.ink.opacity(0.1)))
            .opacity(isEnabled ? 1 : 0.4)
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.35, dampingFraction: 0.65), value: configuration.isPressed)
    }
}

/// Icon and words close together, the icon a touch bigger than the words.
struct ButtonLabel: LabelStyle {
    var spacing: CGFloat = 8
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: spacing) { configuration.icon; configuration.title }
    }
}

/// The well behind a text field.
struct FieldWell: ViewModifier {
    var focused: Bool = false
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.ink.opacity(0.07)))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.ink.opacity(focused ? 0.35 : 0), lineWidth: 1))
    }
}

extension View {
    /// A card of its own: the group color, rounded, no border.
    func card(padding: CGFloat = 16, radius: CGFloat = 24) -> some View {
        self.padding(padding).frame(maxWidth: .infinity, alignment: .leading).cardSurface(radius: radius)
    }
    func cardSurface(radius: CGFloat = 24) -> some View { modifier(CardSurface(radius: radius)) }
    func fieldWell(focused: Bool = false) -> some View { modifier(FieldWell(focused: focused)) }
}

struct CardSurface: ViewModifier {
    var radius: CGFloat = 24
    @Environment(\.rkOnSheet) private var onSheet
    func body(content: Content) -> some View {
        content.background(onSheet ? Color.sheetCard : Color.card, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

/// The 5-second Undo, in glass.
struct UndoToast: View {
    var text: String
    var undo: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(text).tkFont(15).foregroundStyle(Color.ink).lineLimit(2)
            Spacer(minLength: 4)
            Button("Undo", action: undo).buttonStyle(PillButtonStyle(height: 36))
        }
        .padding(.leading, 20).padding(.trailing, 8).padding(.vertical, 8)
        .rocketGlass(Capsule())
        .padding(.horizontal, 16)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}
