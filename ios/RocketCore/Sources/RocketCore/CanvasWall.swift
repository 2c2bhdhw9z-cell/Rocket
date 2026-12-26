import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// The Canvas's three parts. A thing's part is saved in `group`, as the words above it.
public enum CanvasSection: String, CaseIterable, Sendable {
    case screen = "Your app", look = "How it should look", work = "How it should work"
}

extension CanvasItem {
    /// Which part it's in. Things from before the parts existed (or in a group of their own) go by what they are.
    public var section: CanvasSection {
        let g = group?.trimmingCharacters(in: .whitespaces).lowercased()
        if let named = CanvasSection.allCases.first(where: { $0.rawValue.lowercased() == g }) { return named }
        switch kind {
        // The pictures the AI put there were its screenshots of the app.
        case .picture: return addedBy == .agent ? .screen : .look
        case .video: return .look
        default: return .work
        }
    }

    /// The name as it's shown: no ".png" on a picture or ".pdf" on a document.
    public var name: String {
        let ext = (title as NSString).pathExtension
        guard !ext.isEmpty, CanvasKind.forFile(title) == kind, [.picture, .pdf, .video].contains(kind) else { return title }
        let bare = (title as NSString).deletingPathExtension
        return bare.isEmpty ? title : bare
    }

    /// The title to save when it's renamed: a file keeps its ending, because that says what's in it.
    public func title(renamedTo name: String) -> String {
        let ext = (title as NSString).pathExtension
        guard assetRef != nil, kind != .picture, kind != .link, !ext.isEmpty, (name as NSString).pathExtension.lowercased() != ext.lowercased() else { return name }
        return "\(name).\(ext)"
    }

    /// A file name for it on this phone, with an ending other apps understand.
    public var fileName: String {
        let safe = title.replacingOccurrences(of: "/", with: "-")
        guard (safe as NSString).pathExtension.isEmpty else { return safe }
        return kind == .picture ? safe + ".jpg" : kind == .pdf ? safe + ".pdf" : safe
    }

    /// Where a link goes, short: "league.example.com".
    public var site: String? {
        guard let host = url.flatMap({ URLComponents(string: $0)?.host }) else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}

extension Canvas {
    /// What's in one part, in the order it's shown: the app's screens in the order they were made, the rest newest first.
    public func things(in section: CanvasSection) -> [CanvasItem] {
        let list = items.filter { $0.section == section }
        return section == .screen ? list : list.reversed()
    }

    /// The thing a chat step says it put here, if it's really here.
    public func added(by step: ChatStep) -> CanvasItem? {
        guard step.name == "canvas_add", step.ok != false, let title = step.target?.lowercased() else { return nil }
        // A new picture of a screen takes the old one's place, and may be called "scoreboard.png" the second time.
        func bare(_ s: String) -> String { CanvasKind.forFile(s) == .picture ? (s as NSString).deletingPathExtension.lowercased() : s.lowercased() }
        return items.last { $0.title.lowercased() == title } ?? items.last { bare($0.title) == bare(title) }
    }

    /// How far along the app is, from its plan. Nil without one.
    public static func standing(_ roadmap: Roadmap) -> String? {
        let steps = roadmap.ordered
        guard !steps.isEmpty else { return nil }
        if roadmap.allDone { return "Every step of the plan is done." }
        let done = steps.filter { $0.status == .done }.count
        let now = steps.first { $0.status == .inProgress }.map { "“\($0.title)” is being built." }
        let count = done == 0 ? (steps.count == 1 ? "The plan has one step." : "The plan has \(steps.count) steps.")
            : "\(done) of \(steps.count) \(steps.count == 1 ? "step is" : "steps are") done."
        return [count, now].compactMap { $0 }.joined(separator: " ")
    }
}

/// What the owner says about one thing on the Canvas, as it goes to the chat. The first line says which thing it is.
public enum CanvasNote {
    private static let start = "On the Canvas: “"

    public static func message(about item: CanvasItem, _ words: String) -> String {
        let name = item.name.replacingOccurrences(of: "\n", with: " ")
        return "\(start)\(name)” (\(item.id.prefix(8)))\n\(words)"
    }

    /// The thing's name, the start of its id and the owner's own words, from a message made above.
    public static func parse(_ text: String) -> (name: String, id: String, words: String)? {
        guard text.hasPrefix(start) else { return nil }
        let end = text.firstIndex(of: "\n") ?? text.endIndex
        let head = text[..<end].dropFirst(start.count)
        guard head.hasSuffix(")"), let gap = head.range(of: "” (", options: .backwards) else { return nil }
        let words = end == text.endIndex ? "" : String(text[text.index(after: end)...])
        return (String(head[..<gap.lowerBound]), String(head[gap.upperBound...].dropLast()), words)
    }
}

/// How the things on the Canvas share the width: everything keeps its own shape, and rows of one, two or three fill the
/// width with even gaps, so nobody ever has to drag or tidy.
public enum CanvasWall {
    public enum Shape: Equatable, Sendable {
        /// Width over height.
        case picture(Double)
        case note(String)
        /// A link or a file with nothing to show but its name.
        case plain
    }

    public static let gap = 8.0
    /// How high a note on its own gets; what doesn't fit is read when it's opened.
    static let longest = 300.0

    /// Where each thing goes, in points from the top left, in the order given.
    /// `tall`: how high a note is with these words at this width (the app measures its real text).
    public static func places(_ shapes: [Shape], width: Double, tall: (String, Double) -> Double = guess) -> [CGRect] {
        guard width > 40 else { return shapes.map { _ in .zero } }
        var out: [CGRect] = [], y = 0.0
        for row in rows(shapes, width: width, tall: tall) {
            let h = (width - gap * Double(row.count - 1)) / row.reduce(0, +)
            var x = 0.0
            for ratio in row {
                out.append(CGRect(x: x, y: y, width: ratio * h, height: h))
                x += ratio * h + gap
            }
            y += h + gap
        }
        return out
    }

    /// Room a note needs, when nothing can measure it.
    public static func guess(_ text: String, _ width: Double) -> Double {
        let perLine = max(1, (width - 32) / 8.3)
        let lines = text.components(separatedBy: "\n").reduce(0.0) { $0 + max(1, (Double($1.count) / perLine).rounded(.up)) }
        return lines * 22 + 32
    }

    /// The best rows for the whole list, as each thing's width over height: every way to split it is weighed by how close
    /// its rows come to a comfortable height and how well notes fit.
    private static func rows(_ shapes: [Shape], width: Double, tall: (String, Double) -> Double) -> [[Double]] {
        var best: [(cost: Double, rows: [[Double]])] = [(0, [])]
        for i in shapes.indices {
            var pick: (cost: Double, rows: [[Double]])?
            for k in 1...min(3, i + 1) {
                let group = Array(shapes[(i - k + 1)...i])
                if k == 3, !group.allSatisfy(\.isPicture) { continue }
                for ratios in tries(group, width: width, tall: tall) {
                    let c = best[i - k + 1].cost + cost(group, ratios, width: width, tall: tall)
                    if pick == nil || c < pick!.cost { pick = (c, best[i - k + 1].rows + [ratios]) }
                }
            }
            best.append(pick!)
        }
        return best.last!.rows
    }

    /// The shapes worth trying: pictures keep theirs, a note next to something can be narrow or wide.
    private static func tries(_ group: [Shape], width: Double, tall: (String, Double) -> Double) -> [[Double]] {
        group.reduce([[]]) { all, s in
            let options: [Double]
            switch s {
            case .note(let text): options = group.count > 1 ? [0.8, 1, 1.2, 1.4, 1.7] : [width / min(max(60, tall(text, width)), longest)]
            default: options = [group.count > 1 ? s.ratio : max(1.75, min(2.3, s.ratio))]
            }
            return all.flatMap { a in options.map { a + [$0] } }
        }
    }

    private static func cost(_ group: [Shape], _ ratios: [Double], width: Double, tall: (String, Double) -> Double) -> Double {
        let h = (width - gap * Double(group.count - 1)) / ratios.reduce(0, +)
        if group.count == 1 {
            if case .note = group[0] { return 6 }
            // Alone it gets the whole width, which cuts a lot off anything upright.
            return pow((h - 200) / 40, 2) + abs(ratios[0] - group[0].ratio) * (group[0].ratio < 1.2 ? 18 : 4) + 1
        }
        var c = pow((h - 170) / 40, 2) + (group.count == 3 ? 3 : 0)
        for (s, r) in zip(group, ratios) {
            guard case .note(let text) = s else { continue }
            let need = tall(text, h * r)
            c += max(0, need - h) / 12 + max(0, h - need) / 90
        }
        return c
    }
}

private extension CanvasWall.Shape {
    var isPicture: Bool { if case .picture = self { return true }; return false }
    /// Never a sliver, whatever the picture.
    var ratio: Double {
        guard case .picture(let r) = self else { return 1.45 }
        return r.isFinite ? max(0.62, min(2.3, r)) : 1.45
    }
}
