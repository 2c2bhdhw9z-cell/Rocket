import SwiftUI
import UIKit

/// The keyboard closes the same way everywhere (chat, Canvas, Settings, editors, sheets, number pads):
/// scroll or swipe down, or tap anywhere that isn't a text field.
///
/// - Scrolling: `scrollDismissesKeyboard(.interactively)` (iOS 16+) at the root, so the keyboard follows the finger
///   in every scroll view, list, form and text editor below it.
/// - Tap and swipe down outside a field: one gesture pair on the app's window. They don't cancel the touch
///   (`cancelsTouchesInView = false`), so buttons, rows and fields still get every tap, and they ignore touches that
///   start in a text field so tapping or dragging inside one still places the cursor. The window also holds sheets
///   and covers, and a number pad (which has no Return key) closes the same way.
extension View {
    func closesKeyboardEverywhere() -> some View {
        scrollDismissesKeyboard(.interactively)
            .background(KeyboardDismissInstaller().frame(width: 0, height: 0).allowsHitTesting(false))
    }
}

private struct KeyboardDismissInstaller: UIViewRepresentable {
    func makeUIView(context: Context) -> InstallerView { InstallerView() }
    func updateUIView(_ view: InstallerView, context: Context) {}

    final class InstallerView: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            if let window { KeyboardDismisser.shared.install(on: window) }
        }
    }
}

@MainActor
private final class KeyboardDismisser: NSObject, UIGestureRecognizerDelegate {
    static let shared = KeyboardDismisser()
    private var windows = NSHashTable<UIWindow>.weakObjects()

    func install(on window: UIWindow) {
        guard !windows.contains(window) else { return }
        windows.add(window)
        let tap = UITapGestureRecognizer(target: self, action: #selector(close(_:)))
        let swipe = UISwipeGestureRecognizer(target: self, action: #selector(close(_:)))
        swipe.direction = .down
        for g in [tap, swipe] as [UIGestureRecognizer] {
            g.cancelsTouchesInView = false
            g.delaysTouchesBegan = false
            g.delaysTouchesEnded = false
            g.delegate = self
            window.addGestureRecognizer(g)
        }
    }

    @objc private func close(_ g: UIGestureRecognizer) {
        g.view?.endEditing(true)
    }

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        var v: UIView? = touch.view
        while let view = v {
            if view is UITextInput { return false }
            v = view.superview
        }
        return true
    }

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
}
