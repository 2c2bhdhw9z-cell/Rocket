import SwiftUI

// Rocket's own line icons (Assets › Icons, written by ios/tools/icons.py). They are symbols, so they size with the
// text next to them and work in menus and labels like the system's.

enum Ic {
    /// Names that come with data (tool steps, the connector list, pinned files), and which icon each one gets.
    private static let same: [String: String] = [
        "doc": "page", "doc.text": "page", "doc.plaintext": "page", "doc.richtext": "page", "note.text": "note", "book": "skill",
        "folder": "folder", "list.bullet": "plan", "checklist": "plan", "map": "plan", "magnifyingglass": "search", "text.magnifyingglass": "search",
        "terminal": "terminal", "pencil": "pencil", "pencil.and.outline": "pencil", "trash": "trash", "globe": "globe", "safari": "globe", "macwindow": "globe",
        "person.2": "person", "square.and.arrow.down": "save", "cylinder": "storage", "cylinder.split.1x2": "storage",
        "square.on.square": "files", "plus.square.on.square": "pin", "minus.square": "unpin", "square.grid.2x2": "grid",
        "photo": "photo", "film": "preview", "link": "link", "doc.zipper": "zip", "app.badge": "phone", "shippingbox": "phone", "iphone": "phone",
        "brain": "thought", "puzzlepiece.extension": "plug", "creditcard": "card", "dollarsign.circle": "card", "cloud": "cloud", "triangle": "cloud",
        "exclamationmark.triangle": "warn", "bubble.left.and.bubble.right": "chat", "chevron.left.forwardslash.chevron.right": "code",
    ]

    static func asset(_ name: String) -> String { "rk." + (same[name] ?? (name.contains(".") ? "plug" : name)) }
}

extension Image {
    /// One of Rocket's icons, by its short name.
    init(ic name: String) { self.init(Ic.asset(name)) }

    /// Drawn in a square this many points wide.
    func icon(_ box: CGFloat) -> some View { font(.system(size: box * 0.75)).frame(width: box, height: box) }
}

extension Label where Title == Text, Icon == Image {
    init(_ title: LocalizedStringKey, ic: String) { self.init { Text(title) } icon: { Image(ic: ic) } }
    @_disfavoredOverload
    init<S: StringProtocol>(_ title: S, ic: String) { self.init { Text(title) } icon: { Image(ic: ic) } }
}
