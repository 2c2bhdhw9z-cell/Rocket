import SwiftUI

/// A system font that follows the phone's text size (Settings › Display & Brightness › Text Size,
/// and the larger Accessibility sizes). Sizes are the design's sizes at the default setting; they
/// grow and shrink with body text, up to twice the design size so screens keep their layout.
struct ScaledFont: ViewModifier {
    @ScaledMetric private var size: CGFloat
    private let base: CGFloat
    private let weight: Font.Weight
    private let design: Font.Design

    init(size: CGFloat, weight: Font.Weight, design: Font.Design) {
        _size = ScaledMetric(wrappedValue: size, relativeTo: .body)
        base = size; self.weight = weight; self.design = design
    }

    func body(content: Content) -> some View {
        content.font(.system(size: min(size, base * 2), weight: weight, design: design))
    }
}

extension View {
    func tkFont(_ size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> some View {
        modifier(ScaledFont(size: size, weight: weight, design: design))
    }
}
