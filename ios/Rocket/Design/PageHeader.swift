import SwiftUI

/// The top of a sheet or a page inside one: a round glass button, the title in the middle, and at most one action.
struct PageHeader: View {
    enum Leading { case none, back, close }
    /// The one thing to do here (Save, Add).
    struct Action {
        var title: String
        var enabled = true
        var busy = false
        var run: () -> Void
    }
    var title: String
    var leading: Leading = .close
    var action: Action? = nil
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Text(title).tkFont(17, weight: .semibold).foregroundStyle(Color.ink).lineLimit(1)
                .padding(.horizontal, action == nil ? 54 : 92)
                .accessibilityAddTraits(.isHeader)
            HStack {
                switch leading {
                case .back: GlassCircle(ic: "back", label: "Back") { dismiss() }
                case .close: GlassCircle(ic: "close", label: "Close") { dismiss() }
                case .none: EmptyView()
                }
                Spacer()
                if let action {
                    if action.busy { ProgressView().frame(width: 44, height: 44) }
                    else { Button(action.title, action: action.run).buttonStyle(PillButtonStyle(prominent: true, height: 44)).disabled(!action.enabled) }
                }
            }
        }
        .frame(minHeight: 44)
        .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 10)
    }
}

extension View {
    /// Pins the header above a scroll view; what scrolls under it fades out softly.
    func pageHeader(_ title: String, leading: PageHeader.Leading = .close, action: PageHeader.Action? = nil) -> some View {
        self
            .scrollEdgeEffectStyle(.soft, for: .top)
            .safeAreaBar(edge: .top, spacing: 0) { PageHeader(title: title, leading: leading, action: action) }
            .toolbar(.hidden, for: .navigationBar)
    }
}
