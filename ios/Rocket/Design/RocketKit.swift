import SwiftUI
import UIKit
import RocketCore

// The pieces every screen is made of (docs/DESIGN.md): groups and rows, forms, the state ring, app tiles, empty states.

// MARK: State

/// How something is doing. A small ring everywhere: full and ticked when done, turning while it works, amber when a
/// question is open, dotted when it hasn't started, red when it didn't work.
enum Pulse: Equatable {
    case done, busy, need, next, failed

    var color: Color {
        switch self {
        case .done: return .good
        case .need: return .need
        case .failed: return .bad
        case .busy, .next: return .soft
        }
    }
}

struct PulseRing: View {
    var pulse: Pulse
    var size: CGFloat = 15
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        let w = size * 0.115
        ZStack {
            switch pulse {
            case .done:
                Circle().inset(by: w / 2).stroke(lineWidth: w)
                Tick().stroke(style: StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round)).padding(size * 0.29)
            case .busy:
                Circle().inset(by: w / 2).stroke(lineWidth: w).opacity(0.3)
                TimelineView(.animation(minimumInterval: 1 / 60, paused: calm)) { t in
                    let turn = t.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.6) / 1.6
                    Circle().frame(width: size * 0.23, height: size * 0.23)
                        .offset(y: -(size - w) / 2)
                        .rotationEffect(.degrees(calm ? 40 : turn * 360))
                }
            case .need:
                Circle().inset(by: w / 2).stroke(lineWidth: w).opacity(0.3)
                Circle().inset(by: w / 2).trim(from: 0, to: 0.7).stroke(style: StrokeStyle(lineWidth: w, lineCap: .round)).rotationEffect(.degrees(-90))
            case .next:
                Circle().inset(by: w / 2).stroke(style: StrokeStyle(lineWidth: w, lineCap: .round, dash: [size * 0.09, size * 0.155])).opacity(0.6)
            case .failed:
                Circle().inset(by: w / 2).stroke(lineWidth: w)
                Capsule().frame(width: w, height: size * 0.28).offset(y: -size * 0.07)
                Circle().frame(width: w * 1.15, height: w * 1.15).offset(y: size * 0.2)
            }
        }
        .foregroundStyle(pulse.color)
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The tick inside a finished ring, as a shape in a unit box.
private struct Tick: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: r.minX, y: r.minY + r.height * 0.55))
            p.addLine(to: CGPoint(x: r.minX + r.width * 0.37, y: r.minY + r.height * 0.9))
            p.addLine(to: CGPoint(x: r.maxX, y: r.minY + r.height * 0.14))
        }
    }
}

/// One quiet line over a reply: what it was about and how it's doing. "Player stats · Done".
struct StatusLine: View {
    var ic: String
    var title: String
    var word: String
    var pulse: Pulse
    /// Shows a small arrow that turns when the line is open.
    var open: Bool? = nil

    var body: some View {
        HStack(spacing: 7) {
            Image(ic: ic).icon(17)
            PulseRing(pulse: pulse)
            Text(title).lineLimit(1).monospacedDigit()
            Text("·")
            Text(word).foregroundStyle(pulse.color).fixedSize()
            if let open { Image(ic: "go").icon(13).rotationEffect(.degrees(open ? 90 : 0)).foregroundStyle(Color.faint) }
        }
        .tkFont(14.5).foregroundStyle(Color.soft)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(word)")
    }
}

// MARK: Groups and rows

/// A rounded group of rows.
struct RKGroup<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 0) { content() }
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface()
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

/// One row: an icon (or a logo), the title with an optional line under it, a value and an arrow.
struct RKRow: View {
    var icon: String? = nil
    /// A logo from the assets, used instead of `icon`.
    var logo: String? = nil
    var title: String
    var subtitle: String? = nil
    var value: String? = nil
    var valueColor: Color? = nil
    var titleColor: Color? = nil
    enum Accessory { case chevron, external, plain, check }
    var accessory: Accessory = .chevron

    var body: some View {
        HStack(spacing: 14) {
            if let logo {
                Image(logo).renderingMode(.template).resizable().scaledToFit()
                    .frame(width: 20, height: 20).foregroundStyle(Color.soft).frame(width: 24)
            } else if let icon {
                Image(ic: icon).icon(24).foregroundStyle(titleColor ?? .soft)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(title).tkFont(17).foregroundStyle(titleColor ?? .ink).lineLimit(2)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle).tkFont(14.5).foregroundStyle(Color.soft).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 8)
            if let value, !value.isEmpty {
                Text(value).tkFont(15.5).foregroundStyle(valueColor ?? .soft).lineLimit(1).monospacedDigit()
            }
            switch accessory {
            case .chevron: Image(ic: "go").icon(16).foregroundStyle(Color.faint).padding(.leading, -8)
            case .external: Image(ic: "out").icon(17).foregroundStyle(Color.faint).padding(.leading, -8)
            case .check: Image(ic: "check").icon(20).foregroundStyle(Color.ink)
            case .plain: EmptyView()
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .frame(minHeight: 54)
        .contentShape(Rectangle())
    }
}

/// The hairline between rows, starting under the words.
struct RKDivider: View {
    var inset: CGFloat = 54
    var body: some View { Rectangle().fill(Color.line).frame(height: 0.5).padding(.leading, inset) }
}

/// A quiet line under a group.
struct RKFootnote: View {
    var text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).tkFont(14).foregroundStyle(Color.soft)
            .padding(.horizontal, 8)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A quiet name over a group.
struct TKCaps: View {
    var text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).tkFont(15).foregroundStyle(Color.soft)
            .padding(.leading, 8).padding(.top, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A warning is one quiet line where it matters, never a banner.
struct QuietNote: View {
    var text: String
    var ic = "alert"
    var color: Color = .need
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 9) {
            Image(ic: ic).font(.system(size: 15)).foregroundStyle(color)
            Text(text).tkFont(14.5).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: Forms

/// A page of sections that scrolls: what sheets and settings pages are built from.
struct RKForm<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) { content() }
                .frame(maxWidth: 640).frame(maxWidth: .infinity)
                .padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 30)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
    }
}

/// Rows in one rounded group, with a name above and a quiet line below. Every view inside is a row.
struct RKSection<Content: View, Header: View, Footer: View>: View {
    @ViewBuilder var content: () -> Content
    @ViewBuilder var header: () -> Header
    @ViewBuilder var footer: () -> Footer

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            header().tkFont(15).foregroundStyle(Color.soft).padding(.horizontal, 8).padding(.top, 6)
            RKGroup {
                Group(subviews: content()) { rows in
                    ForEach(Array(rows.enumerated()), id: \.element.id) { i, row in
                        if i > 0 { RKDivider(inset: 16) }
                        row.padding(.horizontal, 16).padding(.vertical, 8)
                            .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
                    }
                }
            }
            footer().tkFont(14).foregroundStyle(Color.soft).padding(.horizontal, 8).fixedSize(horizontal: false, vertical: true)
        }
        .tkFont(17).foregroundStyle(Color.ink)
        .buttonStyle(RowButton())
        .labelStyle(RowLabel())
        .labeledContentStyle(RowLabeled())
        .toggleStyle(RowToggle())
        .textFieldStyle(.plain)
    }
}

extension RKSection where Header == EmptyView, Footer == EmptyView {
    init(@ViewBuilder content: @escaping () -> Content) { self.init(content: content, header: { EmptyView() }, footer: { EmptyView() }) }
}
extension RKSection where Footer == EmptyView {
    init(@ViewBuilder content: @escaping () -> Content, @ViewBuilder header: @escaping () -> Header) { self.init(content: content, header: header, footer: { EmptyView() }) }
}
extension RKSection where Header == EmptyView {
    init(@ViewBuilder content: @escaping () -> Content, @ViewBuilder footer: @escaping () -> Footer) { self.init(content: content, header: { EmptyView() }, footer: footer) }
}
extension RKSection where Header == Text, Footer == EmptyView {
    init(_ title: String, @ViewBuilder content: @escaping () -> Content) { self.init(content: content, header: { Text(title) }, footer: { EmptyView() }) }
}

/// A row you tap: the whole width answers. Red when it deletes.
struct RowButton: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(configuration.role == .destructive ? Color.bad : Color.ink)
            .frame(maxWidth: .infinity, minHeight: 38, alignment: .leading)
            .contentShape(Rectangle())
            .opacity(isEnabled ? (configuration.isPressed ? 0.6 : 1) : 0.4)
    }
}

private struct RowLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 14) {
            configuration.icon.font(.system(size: 18)).foregroundStyle(Color.soft).frame(width: 24)
            configuration.title
        }
    }
}

private struct RowLabeled: LabeledContentStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack {
            configuration.label
            Spacer(minLength: 12)
            configuration.content.foregroundStyle(Color.soft).multilineTextAlignment(.trailing)
        }
    }
}

/// The system switch, green when on.
struct RowToggle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Toggle(configuration).toggleStyle(.switch).tint(Color.good)
    }
}

/// Two to six choices side by side; the picked one is lifted.
struct RKSegments<Value: Hashable>: View {
    var options: [(Value, String)]
    @Binding var selection: Value
    @Environment(\.rkOnSheet) private var onSheet
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.0) { value, title in
                let on = value == selection
                Button { withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { selection = value } } label: {
                    Text(title).tkFont(15, weight: .medium).lineLimit(1).minimumScaleFactor(0.7)
                        .foregroundStyle(on ? Color.ink : Color.soft)
                        .padding(.horizontal, 4)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background { if on { Capsule().fill(onSheet ? Color.ink.opacity(0.13) : Color.raised).matchedGeometryEffect(id: "on", in: ns) } }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3)
        .background(onSheet ? Color.sheetCard : Color.card, in: Capsule())
        .sensoryFeedback(.selection, trigger: selection)
    }
}

/// A search field in a soft capsule.
struct RKSearch: View {
    var prompt: String
    @Binding var text: String
    @Environment(\.rkOnSheet) private var onSheet

    var body: some View {
        HStack(spacing: 10) {
            Image(ic: "search").icon(20).foregroundStyle(Color.faint)
            TextField(prompt, text: $text).tkFont(16).textInputAutocapitalization(.never).autocorrectionDisabled().submitLabel(.search)
            if !text.isEmpty {
                Button { text = "" } label: { Image(ic: "close").icon(16).foregroundStyle(Color.faint).frame(width: 32, height: 40).contentShape(Rectangle()) }
                    .buttonStyle(.plain).accessibilityLabel("Clear")
            }
        }
        .padding(.leading, 16).padding(.trailing, 8).frame(minHeight: 48)
        .background(onSheet ? Color.sheetCard : Color.card, in: Capsule())
    }
}

// MARK: Apps and people

/// An app's small tile: its first letter.
struct AppThumb: View {
    var project: Project
    var size: CGFloat = 32

    var body: some View {
        Text(String(project.name.prefix(1)).uppercased())
            .font(.system(size: size * 0.47, weight: .semibold))
            .foregroundStyle(Color.ink)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.31, style: .continuous).fill(Color.raised))
            .overlay(RoundedRectangle(cornerRadius: size * 0.31, style: .continuous).strokeBorder(Color.ink.opacity(0.1), lineWidth: 0.5))
            .accessibilityHidden(true)
    }
}

/// Your GitHub picture in a circle; your first letter until it loads.
struct AvatarImage: View {
    var user: GitHubUser?
    var size: CGFloat = 40

    var body: some View {
        ZStack {
            Circle().fill(Color.ink.opacity(0.08))
            if let first = (user?.name ?? user?.login)?.first {
                Text(String(first).uppercased()).font(.system(size: size * 0.43, weight: .semibold)).foregroundStyle(Color.ink)
            } else {
                Image(ic: "person").icon(size * 0.6).foregroundStyle(Color.soft)
            }
            if let s = user?.avatarUrl, let url = URL(string: s) {
                AsyncImage(url: url) { phase in
                    if let image = phase.image { image.resizable().scaledToFill() }
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(Color.ink.opacity(0.14), lineWidth: 0.5))
        .accessibilityHidden(true)
    }
}

/// Rocket's app icon, for the few screens that say who's talking (sign in, the first steps).
struct RocketBadge: View {
    var size: CGFloat = 92
    var body: some View {
        Image("RocketBadge").resizable().scaledToFill()
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.225, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: size * 0.225, style: .continuous).strokeBorder(Color.white.opacity(0.1), lineWidth: 0.5))
            .accessibilityHidden(true)
    }
}

// MARK: Empty and full-page states

/// An icon in a soft square; an amber dot says something needs you.
struct BadgeIcon: View {
    var ic: String
    var needsYou = false
    var body: some View {
        Image(ic: ic).icon(40).foregroundStyle(Color.ink)
            .frame(width: 84, height: 84)
            .cardSurface(radius: 28)
            .overlay(alignment: .topTrailing) {
                if needsYou { Circle().fill(Color.need).frame(width: 12, height: 12).padding(4).background(Circle().fill(Color.ground)).offset(x: 5, y: -5) }
            }
            .accessibilityHidden(true)
    }
}

/// Nothing here yet: an icon, a title, one line, and what to do about it.
struct EmptyStateCard<Actions: View>: View {
    var icon: String
    var title: String
    var text: String
    var actions: () -> Actions

    init(icon: String, title: String, text: String, @ViewBuilder actions: @escaping () -> Actions) {
        self.icon = icon; self.title = title; self.text = text; self.actions = actions
    }

    var body: some View {
        VStack(spacing: 0) {
            BadgeIcon(ic: icon).padding(.bottom, 20)
            Text(title).tkFont(22, weight: .semibold).foregroundStyle(Color.ink).multilineTextAlignment(.center)
            Text(text).tkFont(16).foregroundStyle(Color.soft).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            actions().padding(.top, 20)
        }
        .frame(maxWidth: 320)
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension EmptyStateCard where Actions == EmptyView {
    init(icon: String, title: String, text: String) { self.init(icon: icon, title: title, text: text) { EmptyView() } }
}

/// Progress in segments, one per step; the step in progress is half filled.
struct SegmentBar: View {
    var parts: [Double]

    var body: some View {
        HStack(spacing: 5) {
            ForEach(Array(parts.enumerated()), id: \.offset) { _, p in
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.raised)
                        Capsule().fill(Color.ink).frame(width: g.size.width * p)
                    }
                }
                .frame(height: 4)
            }
        }
        .accessibilityHidden(true)
    }
}

/// A big page title inside the page (Plan, Files, Your apps).
struct BigTitle: View {
    var text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).tkFont(32, weight: .bold).kerning(-0.6).foregroundStyle(Color.ink)
            .padding(.horizontal, 6)
            .accessibilityAddTraits(.isHeader)
    }
}

/// How long ago, short: "now", "4m", "3d".
func shortAgo(_ d: Date) -> String {
    let s = max(0, Date().timeIntervalSince(d))
    if s < 60 { return "just now" }
    if s < 3600 { return "\(Int(s / 60))m ago" }
    if s < 86400 { return "\(Int(s / 3600))h ago" }
    if s < 7 * 86400 { return "\(Int(s / 86400))d ago" }
    return "\(Int(s / (7 * 86400)))w ago"
}

extension String {
    /// "sentence case" -> "Sentence case".
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

// MARK: Choosing and facts

/// Pick one of a few, each its own row with a tick (inside an RKSection).
struct RKChoices<Value: Hashable>: View {
    var options: [(Value, String)]
    @Binding var selection: Value

    var body: some View {
        ForEach(options, id: \.0) { value, title in
            Button { withAnimation(.snappy) { selection = value } } label: {
                HStack {
                    Text(title).multilineTextAlignment(.leading)
                    Spacer(minLength: 8)
                    if value == selection { Image(ic: "check").icon(20) }
                }
            }
            .accessibilityAddTraits(value == selection ? .isSelected : [])
        }
    }
}

/// A name and its value, for reading only.
struct RKFacts: View {
    var facts: [(String, String)]
    init(_ facts: [(String, String?)]) { self.facts = facts.compactMap { f in f.1.map { (f.0, $0) } } }

    var body: some View {
        RKGroup {
            ForEach(Array(facts.enumerated()), id: \.offset) { i, f in
                if i > 0 { RKDivider(inset: 16) }
                RKRow(title: f.0, value: f.1, accessory: .plain).accessibilityElement(children: .combine)
            }
        }
    }
}

/// Working on something, with what it is.
struct BusyLine: View {
    var text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        HStack(spacing: 12) { ProgressView(); Text(text).tkFont(16).foregroundStyle(Color.soft) }
            .accessibilityElement(children: .combine)
    }
}

/// Loading, a problem or nothing yet, in the middle of an empty sheet.
struct PageNote: View {
    var text: String?
    var problem = false
    var body: some View {
        Group {
            if let text {
                Text(text).tkFont(16).foregroundStyle(problem ? Color.need : Color.soft).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            } else { ProgressView() }
        }
        .padding(24).frame(maxWidth: .infinity, minHeight: 260)
    }
}

/// A full page with one thing on it: a picture, a title and a line in the middle, and the choices at the bottom.
struct FullPage<Art: View, Extra: View, Actions: View>: View {
    var title: String
    var text: String
    /// Names the title for tests.
    var titleID = ""
    @ViewBuilder var art: () -> Art
    @ViewBuilder var extra: () -> Extra
    @ViewBuilder var actions: () -> Actions

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                art().padding(.bottom, 26)
                Text(title).tkFont(28, weight: .bold).kerning(-0.5).foregroundStyle(Color.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader).accessibilityIdentifier(titleID)
                Text(text).tkFont(17).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 310).padding(.top, 10)
                extra().padding(.top, 22)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: 560).frame(maxWidth: .infinity)
            .padding(.horizontal, 24).padding(.vertical, 24)
        }
        .defaultScrollAnchor(.center, for: .alignment)
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaBar(edge: .bottom) {
            VStack(spacing: 10) { actions() }
                .frame(maxWidth: 560)
                .padding(.horizontal, 24).padding(.top, 8).padding(.bottom, 6)
        }
        .tkPage()
    }
}
