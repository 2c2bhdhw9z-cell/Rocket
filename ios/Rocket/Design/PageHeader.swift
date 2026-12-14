import SwiftUI

/// One pinned header for sheet and pushed pages (Settings, Connectors): a back or close glass button
/// and the title, with the content scrolling underneath and dissolving into it (scroll edge effect).
/// Large: the button row, then a big title (pushed pages). Inline: close, a centred title (the Settings sheet).
struct PageHeader: View {
    enum Leading { case none, back, close }
    enum Trailing { case none, close }
    var title: String
    var leading: Leading = .none
    var trailing: Trailing = .none
    var inline = false
    @Environment(\.dismiss) private var dismiss
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        if inline {
            ZStack {
                Text(title)
                    .tkFont(17, weight: .semibold)
                    .foregroundStyle(t.text)
                    .lineLimit(1)
                    .padding(.horizontal, 64)
                    .accessibilityAddTraits(.isHeader)
                HStack {
                    leadingButton
                    Spacer()
                    if trailing == .close { GlassCircle(systemName: "xmark", label: "Close") { dismiss() } }
                }
            }
            .frame(minHeight: 46)
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 8)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                if leading != .none || trailing != .none {
                    HStack {
                        leadingButton
                        Spacer()
                        if trailing == .close {
                            GlassCircle(systemName: "xmark", label: "Close") { dismiss() }
                        }
                    }
                }
                Text(title)
                    .tkFont(34, weight: .bold)
                    .foregroundStyle(t.text)
                    .accessibilityAddTraits(.isHeader)
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 10)
        }
    }

    @ViewBuilder private var leadingButton: some View {
        switch leading {
        case .back: GlassCircle(systemName: "chevron.left", label: "Back") { dismiss() }
        case .close: GlassCircle(systemName: "xmark", label: "Close") { dismiss() }
        case .none: EmptyView()
        }
    }
}

extension View {
    /// Pins `PageHeader` above this scroll view; content fades under it instead of overlapping the title.
    func pageHeader(_ title: String, leading: PageHeader.Leading = .none, trailing: PageHeader.Trailing = .none, inline: Bool = false) -> some View {
        self
            .scrollEdgeEffectStyle(.hard, for: .top)
            .safeAreaBar(edge: .top, spacing: 0) {
                PageHeader(title: title, leading: leading, trailing: trailing, inline: inline)
            }
            .toolbar(.hidden, for: .navigationBar)
    }
}
