import SwiftUI
import RocketCore

/// The Canvas: an endless board with no edges. One finger pans anywhere, pinch zooms, drag a card to move it
/// (to any position, negative too). Nothing scrolls or bounces; the dots move with the board.
/// Card positions are the x/y already saved in canvas.json, so the AI's Tidy up and the
/// board agree on where things are.
struct CanvasBoard<ItemMenu: View>: View {
    let slug: String
    let items: [CanvasItem]
    var open: (CanvasItem) -> Void
    @ViewBuilder var menu: (CanvasItem) -> ItemMenu
    @Environment(AppModel.self) private var model

    @State private var scale: CGFloat = 1
    @State private var baseScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var baseOffset: CGSize = .zero
    @State private var moving: String?
    @State private var moveBy: CGSize = .zero
    @State private var fitted = false

    private static var minScale: CGFloat { 0.25 }
    private static var maxScale: CGFloat { 2.5 }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                DotGrid(offset: offset, scale: scale)
                    .contentShape(Rectangle())
                    .gesture(pan)
                ZStack(alignment: .topLeading) {
                    ForEach(items) { item in
                        card(item)
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                .scaleEffect(scale, anchor: .topLeading)
                .offset(offset)
            }
            .clipped()
            .simultaneousGesture(zoom(center: CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)))
            .overlay(alignment: .bottomLeading) {
                Button { fit(geo.size, animated: true) } label: {
                    Label("Fit", systemImage: "arrow.down.right.and.arrow.up.left")
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(.regularMaterial, in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(20)
                .accessibilityLabel("Fit the whole board on screen")
            }
            .onAppear { if !fitted { fit(geo.size, animated: false); fitted = true } }
        }
    }

    private func card(_ item: CanvasItem) -> some View {
        let extra = moving == item.id ? moveBy : .zero
        return CanvasCard(slug: slug, item: item)
            .frame(width: CGFloat(max(item.w, 160)), height: CGFloat(max(item.h, 150)))
            .offset(x: CGFloat(item.x) + extra.width, y: CGFloat(item.y) + extra.height)
            .zIndex(moving == item.id ? 1 : 0)
            .onTapGesture { open(item) }
            .contextMenu { menu(item) }
            .gesture(
                DragGesture(minimumDistance: 8)
                    .onChanged { v in
                        moving = item.id
                        moveBy = CGSize(width: v.translation.width / scale, height: v.translation.height / scale)
                    }
                    .onEnded { v in
                        let nx: Double = item.x + Double(v.translation.width / scale)
                        let ny: Double = item.y + Double(v.translation.height / scale)
                        moving = nil; moveBy = .zero
                        model.updateCanvas(slug, "rocket: canvas move \(item.title)") { c in
                            if let i = c.items.firstIndex(where: { $0.id == item.id }) {
                                c.items[i].x = nx.rounded(); c.items[i].y = ny.rounded()
                            }
                        }
                    }
            )
    }

    private var pan: some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { v in
                offset = CGSize(width: baseOffset.width + v.translation.width, height: baseOffset.height + v.translation.height)
            }
            .onEnded { _ in baseOffset = offset }
    }

    /// Zooms about the middle of the screen, so what you're looking at stays put.
    private func zoom(center: CGPoint) -> some Gesture {
        MagnifyGesture()
            .onChanged { v in
                let next = min(Self.maxScale, max(Self.minScale, baseScale * v.magnification))
                let k = next / baseScale
                offset = CGSize(width: center.x - (center.x - baseOffset.width) * k,
                                height: center.y - (center.y - baseOffset.height) * k)
                scale = next
            }
            .onEnded { _ in baseScale = scale; baseOffset = offset }
    }

    /// Shows every card, never bigger than actual size.
    private func fit(_ size: CGSize, animated: Bool) {
        guard !items.isEmpty, size.width > 0 else { return }
        let maxX = CGFloat(items.map { $0.x + $0.w }.max() ?? 0)
        let maxY = CGFloat(items.map { $0.y + max($0.h, 150) }.max() ?? 0)
        let minX = CGFloat(items.map(\.x).min() ?? 0)
        let minY = CGFloat(items.map(\.y).min() ?? 0)
        let pad: CGFloat = 24
        let fitW = (size.width - pad * 2) / max(1, maxX - minX)
        let fitH = (size.height - pad * 2 - 90) / max(1, maxY - minY)
        let s: CGFloat = min(1, max(Self.minScale, min(fitW, fitH)))
        let change = {
            scale = s; baseScale = s
            offset = CGSize(width: pad - minX * s, height: pad - minY * s)
            baseOffset = offset
        }
        if animated { withAnimation(.smooth, change) } else { change() }
    }
}
