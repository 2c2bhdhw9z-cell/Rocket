import SwiftUI

/// One pinned header for sheet and pushed pages (Settings, Connections): a back or close glass button
/// and the large title, with the content scrolling underneath and dissolving into it (scroll edge effect).
struct PageHeader: View {
    enum Leading { case none, back }
    enum Trailing { case none, close }
    var title: String
    var leading: Leading = .none
    var trailing: Trailing = .none
    @Environment(\.dismiss) private var dismiss
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        VStack(alignment: .leading, spacing: 6) {
            if leading != .none || trailing != .none {
                HStack {
                    if leading == .back {
                        GlassCircle(systemName: "chevron.left", label: "Back") { dismiss() }
                    }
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

extension View {
    /// Pins `PageHeader` above this scroll view; content fades under it instead of overlapping the title.
    func pageHeader(_ title: String, leading: PageHeader.Leading = .none, trailing: PageHeader.Trailing = .none) -> some View {
        self
            .scrollEdgeEffectStyle(.hard, for: .top)
            .safeAreaBar(edge: .top, spacing: 0) {
                PageHeader(title: title, leading: leading, trailing: trailing)
            }
            .toolbar(.hidden, for: .navigationBar)
    }
}
