import SwiftUI

/// Swipe a row left to show Delete, like Mail and Messages, for rows that aren't in a List.
/// A mostly-sideways drag opens it; vertical drags still scroll the page.
struct SwipeToDelete: ViewModifier {
    var label = "Delete"
    let delete: () -> Void
    @State private var dx: CGFloat = 0
    @State private var open = false
    private let width: CGFloat = 88

    func body(content: Content) -> some View {
        ZStack(alignment: .trailing) {
            if dx < 0 {
                Button(role: .destructive) { withAnimation(.snappy) { dx = 0; open = false }; delete() } label: {
                    Label(label, systemImage: "trash").labelStyle(.iconOnly)
                        .font(.system(size: 17, weight: .semibold)).foregroundStyle(.white)
                        .frame(width: max(0, -dx), height: 44)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.red))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(label)
            }
            content
                .offset(x: dx)
                .simultaneousGesture(
                    DragGesture(minimumDistance: 18)
                        .onChanged { v in
                            guard abs(v.translation.width) > abs(v.translation.height) * 1.5 else { return }
                            dx = min(0, (open ? -width : 0) + v.translation.width)
                        }
                        .onEnded { v in
                            withAnimation(.snappy) {
                                if dx < -width * 2.2 { dx = 0; open = false; delete() }
                                else if dx < -width / 2 { dx = -width - 8; open = true }
                                else { dx = 0; open = false }
                            }
                        }
                )
        }
        .accessibilityAction(named: Text(label), delete)
    }
}

extension View {
    func swipeToDelete(_ label: String = "Delete", _ delete: @escaping () -> Void) -> some View {
        modifier(SwipeToDelete(label: label, delete: delete))
    }
}
