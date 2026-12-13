import SwiftUI
import PencilKit

/// Draw on a photo before sending it: Apple's own pen tools over the picture, flattened into one image.
struct MarkupSheet: View {
    let image: UIImage
    var done: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var canvas = PKCanvasView()
    @State private var canvasSize: CGSize = .zero

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                let fit = fitted(image.size, in: geo.size)
                ZStack {
                    Color.black.ignoresSafeArea()
                    Image(uiImage: image).resizable().frame(width: fit.width, height: fit.height)
                    PencilCanvas(canvas: canvas).frame(width: fit.width, height: fit.height)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .onChange(of: geo.size, initial: true) { _, s in
                    let f = fitted(image.size, in: s)
                    canvasSize = f
                    if LaunchOptions.screen == "workspace-markup", f.width > 0, canvas.drawing.strokes.isEmpty { canvas.drawing = demoCircle(in: f) }
                }
            }
            .navigationTitle("Mark up")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .principal) {
                    HStack(spacing: 4) {
                        Button { canvas.undoManager?.undo() } label: { Image(systemName: "arrow.uturn.backward") }
                            .accessibilityLabel("Undo")
                        Button { canvas.drawing = PKDrawing() } label: { Image(systemName: "trash") }
                            .accessibilityLabel("Clear drawing")
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { done(flatten()); dismiss() }.fontWeight(.semibold)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    /// The screenshot run shows a circle drawn round the button.
    private func demoCircle(in size: CGSize) -> PKDrawing {
        let c = CGPoint(x: size.width * 0.5, y: size.height * 0.88)
        let pts = (0...48).map { i -> PKStrokePoint in
            let a = Double(i) / 48 * 2 * .pi
            let p = CGPoint(x: c.x + cos(a) * size.width * 0.22, y: c.y + sin(a) * size.height * 0.05)
            return PKStrokePoint(location: p, timeOffset: Double(i) * 0.01, size: CGSize(width: 6, height: 6), opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2)
        }
        return PKDrawing(strokes: [PKStroke(ink: PKInk(.pen, color: .systemRed), path: PKStrokePath(controlPoints: pts, creationDate: Date()))])
    }

    private func fitted(_ img: CGSize, in box: CGSize) -> CGSize {
        guard img.width > 0, img.height > 0, box.width > 0, box.height > 0 else { return .zero }
        let s = min(box.width / img.width, box.height / img.height)
        return CGSize(width: img.width * s, height: img.height * s)
    }

    /// The photo at full size with the drawing scaled up on top.
    private func flatten() -> UIImage {
        guard canvasSize.width > 0, !canvas.drawing.strokes.isEmpty else { return image }
        let scale = image.size.width / canvasSize.width
        let ink = canvas.drawing.image(from: CGRect(origin: .zero, size: canvasSize), scale: scale * image.scale)
        let format = UIGraphicsImageRendererFormat(); format.scale = image.scale
        return UIGraphicsImageRenderer(size: image.size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: image.size))
            ink.draw(in: CGRect(origin: .zero, size: image.size))
        }
    }
}

/// PKCanvasView with the system tool picker, starting on a red pen.
struct PencilCanvas: UIViewRepresentable {
    let canvas: PKCanvasView

    func makeUIView(context: Context) -> PKCanvasView {
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.drawingPolicy = .anyInput
        canvas.tool = PKInkingTool(.pen, color: .systemRed, width: 6)
        context.coordinator.picker.setVisible(true, forFirstResponder: canvas)
        context.coordinator.picker.addObserver(canvas)
        DispatchQueue.main.async { canvas.becomeFirstResponder() }
        return canvas
    }

    func updateUIView(_ v: PKCanvasView, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator() }
    final class Coordinator { let picker = PKToolPicker() }
}
