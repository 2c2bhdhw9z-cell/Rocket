import SwiftUI
import UIKit

/// A service's logo in a rounded tile, from the pictures bundled with the app (Assets › ConnectorLogos, taken from
/// Fly.io's connector catalog). Colour logos sit on white; one-colour marks are drawn in the text colour. A service
/// without a picture gets its first letter.
struct ConnectorLogo: View {
    var provider: String
    var name: String
    var size: CGFloat = 40
    /// For a custom connection: what it points at (deepseek, openrouter…), which picks the picture.
    var logo: String? = nil
    @Environment(\.colorScheme) private var scheme
    @Environment(Appearance.self) private var appearance

    /// The asset to draw: the service's own logo, else a model maker's mark (DeepSeek, xAI, Qwen…).
    private var asset: String? {
        for n in [logo.map { "cx-\($0)" }, "cx-\(provider)", logo.map { "logo-\($0)" }].compactMap({ $0 }) where UIImage(named: n) != nil { return n }
        return nil
    }

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        let name = asset
        let mark = name.flatMap { UIImage(named: $0) }?.renderingMode == .alwaysTemplate || name?.hasPrefix("logo-") == true
        let shape = RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
        ZStack {
            shape.fill(name != nil && !mark ? Color.white : t.text.opacity(t.dark ? 0.1 : 0.06))
            if let name {
                Image(name)
                    .renderingMode(mark ? .template : .original)
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(t.text)
                    .padding(size * 0.2)
            } else {
                Text(String(self.name.prefix(1)).uppercased())
                    .font(.system(size: size * 0.42, weight: .semibold, design: .rounded))
                    .foregroundStyle(t.text)
            }
        }
        .frame(width: size, height: size)
        .overlay(shape.strokeBorder(t.hairline, lineWidth: 0.5))
        .accessibilityHidden(true)
    }
}
