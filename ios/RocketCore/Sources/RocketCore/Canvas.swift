import Foundation

/// The Canvas (rules 30-35): one per project, stored in rocket-data at projects/<slug>/canvas.json. It shows the app
/// itself and what it should be like: a line about it, its own screens, then what the owner and the AI put under
/// "How it should look" and "How it should work" (CanvasSection). How it's laid out: CanvasWall.
/// Files are release assets on the project repo's "canvas" release, never in the code tree.
public enum CanvasKind: String, Codable, CaseIterable, Sendable {
    case file, picture, pdf, ipa, apk, zip, video, link, note
    case projectNotes = "project_notes"

    public var symbol: String {
        switch self {
        case .file: return "doc"
        case .picture: return "photo"
        case .pdf: return "doc.richtext"
        case .ipa: return "app.badge"
        case .apk: return "shippingbox"
        case .zip: return "doc.zipper"
        case .video: return "film"
        case .link: return "link"
        case .note: return "note.text"
        case .projectNotes: return "brain"
        }
    }

    /// Picks the kind from a file name, the way the share sheet and Files hand them over.
    public static func forFile(_ name: String) -> CanvasKind {
        switch (name as NSString).pathExtension.lowercased() {
        case "png", "jpg", "jpeg", "heic", "gif", "webp": return .picture
        case "pdf": return .pdf
        case "ipa": return .ipa
        case "apk": return .apk
        case "zip": return .zip
        case "mov", "mp4", "m4v": return .video
        default: return .file
        }
    }
}

public enum AddedBy: String, Codable, Sendable { case owner, agent }

public struct CanvasItem: Codable, Equatable, Identifiable, Hashable, Sendable {
    public var id: String
    public var kind: CanvasKind
    public var title: String
    public var x: Double
    public var y: Double
    public var w: Double
    public var h: Double
    public var group: String?
    public var remember: Bool
    public var summary: String?
    public var addedBy: AddedBy
    public var size: Int?
    public var assetRef: String?
    public var text: String?
    public var url: String?
    public var versions: [String]
    public var updatedAt: Date

    public init(id: String = UUID().uuidString.lowercased(), kind: CanvasKind, title: String, x: Double = 40, y: Double = 40,
                w: Double = 240, h: Double = 180, group: String? = nil, remember: Bool = false, summary: String? = nil,
                addedBy: AddedBy = .owner, size: Int? = nil, assetRef: String? = nil, text: String? = nil, url: String? = nil,
                versions: [String] = [], updatedAt: Date = Date()) {
        self.id = id; self.kind = kind; self.title = title; self.x = x; self.y = y; self.w = w; self.h = h
        self.group = group; self.remember = remember; self.summary = summary; self.addedBy = addedBy; self.size = size
        self.assetRef = assetRef; self.text = text; self.url = url; self.versions = versions; self.updatedAt = updatedAt
    }

    enum CodingKeys: String, CodingKey { case id, kind, title, x, y, w, h, group, remember, summary, addedBy, size, assetRef, text, url, versions, updatedAt }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        kind = (try? c.decode(CanvasKind.self, forKey: .kind)) ?? .file
        title = (try? c.decode(String.self, forKey: .title)) ?? "Untitled"
        x = (try? c.decode(Double.self, forKey: .x)) ?? 40
        y = (try? c.decode(Double.self, forKey: .y)) ?? 40
        w = (try? c.decode(Double.self, forKey: .w)) ?? 240
        h = (try? c.decode(Double.self, forKey: .h)) ?? 180
        group = try? c.decodeIfPresent(String.self, forKey: .group)
        remember = (try? c.decode(Bool.self, forKey: .remember)) ?? false
        summary = try? c.decodeIfPresent(String.self, forKey: .summary)
        addedBy = (try? c.decode(AddedBy.self, forKey: .addedBy)) ?? .agent
        size = try? c.decodeIfPresent(Int.self, forKey: .size)
        assetRef = try? c.decodeIfPresent(String.self, forKey: .assetRef)
        text = try? c.decodeIfPresent(String.self, forKey: .text)
        url = try? c.decodeIfPresent(String.self, forKey: .url)
        versions = (try? c.decode([String].self, forKey: .versions)) ?? []
        updatedAt = (try? c.decode(Date.self, forKey: .updatedAt)) ?? Date()
    }
}

public struct Canvas: Codable, Equatable, Sendable {
    public var items: [CanvasItem] = []
    /// One plain sentence saying what the app is (the AI writes it).
    public var about: String?
    public init(items: [CanvasItem] = [], about: String? = nil) { self.items = items; self.about = about }

    /// The first free spot in a 4-wide grid (a spot is taken when a card's corner sits in it). The Canvas lays itself
    /// out now; these places only matter to versions of the app from before it did.
    public func nextSpot() -> (Double, Double) {
        var n = 0
        while true {
            let x = 40 + Double(n % 4) * 260, y = 40 + Double(n / 4) * 220
            if !items.contains(where: { abs($0.x - x) < 130 && abs($0.y - y) < 110 }) { return (x, y) }
            n += 1
        }
    }

    /// Rule 35: a file with the same name as an existing item becomes a new version of that card.
    public mutating func addFile(title: String, assetRef: String, size: Int, now: Date = Date()) -> CanvasItem {
        let id = put(CanvasItem(kind: CanvasKind.forFile(title), title: title, addedBy: .owner, size: size, assetRef: assetRef, updatedAt: now))
        return items.first { $0.id == id }!
    }

    /// Puts something the owner added here and says which thing it became: a file with the name of one that's already here
    /// is a new version of it (rule 35). Doing it twice changes nothing.
    @discardableResult
    public mutating func put(_ item: CanvasItem) -> String {
        if let here = items.first(where: { $0.id == item.id || ($0.assetRef != nil && $0.assetRef == item.assetRef) }) { return here.id }
        if item.assetRef != nil, item.kind != .link, let i = items.firstIndex(where: { $0.title == item.title && $0.assetRef != nil && $0.kind != .link }) {
            if let old = items[i].assetRef { items[i].versions.append(old) }
            items[i].assetRef = item.assetRef
            items[i].size = item.size
            items[i].summary = nil
            items[i].updatedAt = item.updatedAt
            return items[i].id
        }
        var new = item
        (new.x, new.y) = nextSpot()
        items.append(new)
        return new.id
    }

    /// "Photo", then "Photo 2": a stand-in name nothing here has yet.
    public func freeTitle(_ name: String) -> String {
        let taken = Set(items.map { $0.title.lowercased() })
        guard taken.contains(name.lowercased()) else { return name }
        return (2...).lazy.map { "\(name) \($0)" }.first { !taken.contains($0.lowercased()) }!
    }

    public func search(_ q: String) -> [CanvasItem] {
        let s = q.trimmingCharacters(in: .whitespaces).lowercased()
        guard !s.isEmpty else { return items }
        return items.filter { [$0.title, $0.summary ?? "", $0.text ?? "", $0.section.rawValue].joined(separator: " ").lowercased().contains(s) }
    }
}
