import SwiftUI
import UIKit

/// A service's own logo on a white tile, the same tile for every service, in light and dark. The pictures (Assets ›
/// ConnectorLogos) are drawn by ios/tools/logos.mjs from ios/tools/logos, which also gives them all the same visual size.
/// A service Fly.io adds later has no picture yet: it gets a plug, never a letter.
struct ConnectorLogo: View {
    /// Fly.io's key for the service, or one of Rocket's own (`oneprovider`, `openrouter`…).
    var provider: String
    var size: CGFloat = 40
    /// For a custom connection: what it points at (vilao, deepseek…), which picks the picture.
    var logo: String? = nil

    private var picture: UIImage? {
        [logo, provider].compactMap { $0 }.lazy.compactMap { UIImage(named: "cx-\($0)") }.first
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
        Group {
            if let picture {
                Image(uiImage: picture).resizable().interpolation(.high)
            } else {
                Image(ic: "plug").icon(size * 0.55).foregroundStyle(Color.black.opacity(0.8))
            }
        }
        .frame(width: size, height: size)
        .background(.white, in: shape)
        .overlay(shape.strokeBorder(Color.line, lineWidth: 0.5))
        .accessibilityHidden(true)
    }
}
