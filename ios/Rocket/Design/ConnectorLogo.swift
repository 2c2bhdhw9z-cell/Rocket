import SwiftUI
import UIKit

/// A service's logo in a rounded tile, from the pictures bundled with the app (Assets › ConnectorLogos, taken from
/// Fly.io's connector catalog). Colour logos sit on white; one-colour marks are drawn in the text colour. A service
/// without a picture gets its first letter.
struct ConnectorLogo: View {
    var provider: String
    var name: String
    var size: CGFloat = 40
    @Environment(\.colorScheme) private var scheme
    @Environment(Appearance.self) private var appearance

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        let image = UIImage(named: "cx-\(provider)")
        let mark = image?.renderingMode == .alwaysTemplate
        let shape = RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
        ZStack {
            shape.fill(image != nil && !mark ? Color.white : t.text.opacity(t.dark ? 0.1 : 0.06))
            if image != nil {
                Image("cx-\(provider)")
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(t.text)
                    .padding(size * 0.2)
            } else {
                Text(String(name.prefix(1)).uppercased())
                    .font(.system(size: size * 0.42, weight: .semibold, design: .rounded))
                    .foregroundStyle(t.text)
            }
        }
        .frame(width: size, height: size)
        .overlay(shape.strokeBorder(t.hairline, lineWidth: 0.5))
        .accessibilityHidden(true)
    }
}
