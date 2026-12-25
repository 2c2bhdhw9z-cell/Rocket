import Foundation

/// Who gave an app or a chat its name (`name_source` / `title_source` in rocket-data; missing in files from older versions).
public enum NameSource: String, Sendable {
    /// Rocket's stand-in, or a name written before the owner said what to make. The AI may still replace it.
    case draft
    /// Written by the AI once it was clear what the thing is. Stays.
    case ai
    /// Typed by the owner. Nothing ever replaces it.
    case owner
}

/// What Rocket calls things. The AI writes the names on the build computer; this is what the phone shows until then,
/// and the rules for when a name may still change.
public enum Naming {
    public static let newApp = "New App"
    public static let newChat = "New chat"
    public static let firstChat = "First chat"
    public static let note = "Note"

    // MARK: Until the AI has answered

    private static let making = "make|build|create|design|develop|code|write|generate|need|want|give"
    /// Words about how it's made, which say nothing about what it is.
    private static let how: Set<String> = [
        "a", "an", "the", "my", "our", "me", "us", "some", "one", "new", "single", "self", "contained", "selfcontained", "standalone", "simple", "small",
        "little", "basic", "quick", "nice", "cool", "beautiful", "modern", "good", "really", "very", "just", "html", "html5", "css", "javascript", "js", "react", "swift",
        "swiftui", "file", "page", "webpage", "website", "site", "web", "app", "application", "apps", "mobile", "ios", "iphone", "ipad", "android",
        "program", "project", "thing", "something", "called", "named",
        "in", "with", "of", "for", "to", "that", "which", "where", "about", "showing", "shows", "show", "displaying", "featuring", "and", "using",
    ]
    /// The thing being described ends here.
    private static let ends: Set<String> = [
        "that", "which", "where", "when", "while", "who", "with", "using", "use", "in", "on", "at", "from", "by", "so", "because", "please", "then", "but", "if",
        "it", "its", "i", "you", "we", "they", "is", "are", "should", "must", "can", "will", "like", "as", "into", "over", "under", "via",
    ]
    private static let small: Set<String> = ["a", "an", "the", "of", "for", "to", "and", "or"]

    /// The name an app has for the few seconds before the AI answers, and keeps when it can't: what the request says
    /// to make ("Make a self-contained page with a pelican riding a bike at sunset" is "Pelican Riding a Bike"),
    /// or plain "New App" when that isn't clear. Never simply the first words of the request.
    public static func standIn(for request: String) -> String {
        // The first sentence that asks for something to be made.
        let plain = request.replacingOccurrences(of: "’", with: "'")
        guard let m = plain.range(of: #"(?i)\b(?:"# + making + #")\b(?:\s+(?:me|us|to\s+(?:make|build|create|have)))*\s+(?:a|an|the|my|our|some|one)\b"#, options: .regularExpression)
        else { return newApp }
        let rest = String(plain[m.upperBound...])
        // Up to the end of that part of the sentence.
        let part = rest.prefix { !".,;:!?\n()\"“”".contains($0) }
        var words = part.split(whereSeparator: { !$0.isLetter && !$0.isNumber && $0 != "'" }).map(String.init)
        while let w = words.first, how.contains(w.lowercased()) { words.removeFirst() }
        var kept: [String] = []
        for w in words {
            if ends.contains(w.lowercased()) || kept.count == 6 { break }
            kept.append(w)
        }
        while let w = kept.last, small.contains(w.lowercased()) { kept.removeLast() }
        guard kept.contains(where: { $0.count > 2 && $0.contains(where: \.isLetter) }) else { return newApp }
        return clip(title(kept))
    }

    /// "pelican riding a bike" -> "Pelican Riding a Bike"; words the owner wrote with capitals keep them.
    static func title(_ words: [String]) -> String {
        words.enumerated().map { i, w in
            if w.contains(where: \.isUppercase) { return w }
            return i > 0 && small.contains(w) ? w : String(w.prefix(1)).uppercased() + w.dropFirst()
        }.joined(separator: " ")
    }

    /// At most `max` characters, cut between words.
    static func clip(_ s: String, _ max: Int = 40) -> String {
        guard s.count > max else { return s }
        var words = s.split(separator: " ").map(String.init)
        while words.count > 1, words.joined(separator: " ").count > max { words.removeLast() }
        while words.count > 1, let w = words.last, small.contains(w.lowercased()) { words.removeLast() }
        return String(words.joined(separator: " ").prefix(max))
    }

    /// A name for something brought in, from its file or repository: "tip-calculator-main" -> "Tip Calculator".
    public static func fromFile(_ name: String) -> String {
        var words = name.replacingOccurrences(of: ".git", with: "").split(whereSeparator: { "-_ .".contains($0) }).map(String.init)
        // GitHub's ZIPs end in the branch's name.
        if words.count > 1, let last = words.last?.lowercased(), ["main", "master"].contains(last) { words.removeLast() }
        let out = title(words)
        return out.isEmpty ? "Imported App" : out
    }

    // MARK: Names from before

    /// Versions up to build 208 called an app by the first three words of its first message. True when that's where
    /// this name came from, so the AI may give it a real one. A name the owner typed never matches.
    public static func isFirstWords(_ name: String, of firstMessage: String) -> Bool {
        name == firstWords(firstMessage)
    }

    static func firstWords(_ message: String) -> String {
        // The phone adds a line per attachment to what it shows.
        let text = message.split(separator: "\n").filter { !$0.hasPrefix("📎") }.joined(separator: "\n")
        let stop: Set<String> = ["a", "an", "the", "make", "build", "create", "me", "app", "for", "my", "to", "that", "i", "want", "please"]
        let words = text.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        let keep = words.filter { !stop.contains($0.lowercased()) }.prefix(3)
        let name = (keep.isEmpty ? words.prefix(3) : keep).map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")
        return name.isEmpty ? "New app" : name
    }

    /// "First chat", "New chat", "Chat", "First chat (part 2)" and "Fork 1 of …" are Rocket's own stand-ins.
    static func isStandInChat(_ title: String) -> Bool {
        title.range(of: #"^((First chat|New chat|Chat)( \(part \d+\))?|Fork( \d+ of .+)?)$"#, options: .regularExpression) != nil
    }

    // MARK: Asking the AI

    /// Messages the AI has seen without the owner saying what to make: after this many it stops being asked.
    public static let patience = 8

    /// What the AI gets to name a chat (and its app) from: the first messages, without the ones copied into a fork.
    public static func messages(_ thread: [ChatMessage]) -> [ChatMessage] {
        let copied = thread.lastIndex { $0.role == .system && $0.text.hasPrefix("Forked from") }
        let own = copied.map { Array(thread[(thread.index(after: $0))...]) } ?? thread
        return Array(own.filter { [.owner, .assistant].contains($0.role) && !$0.text.isEmpty }.prefix(2 * patience))
    }
}

extension Project {
    /// The AI may name this app: it still has Rocket's stand-in (or a name from before it was clear what the app is).
    public var needsName: Bool { nameSource == NameSource.draft.rawValue }

    /// Puts in the AI's name, unless the name changed since it was asked for or the owner typed one.
    @discardableResult
    public mutating func takeName(_ new: String, instead was: String, settled: Bool) -> Bool {
        guard name == was, nameSource != NameSource.owner.rawValue, !new.isEmpty else { return false }
        name = new
        nameSource = (settled ? NameSource.ai : .draft).rawValue
        return true
    }
}

extension ChatThread {
    /// The AI may name this chat. Chats from before had no source: only Rocket's own stand-ins count.
    public var needsName: Bool {
        titleSource.map { $0 == NameSource.draft.rawValue } ?? Naming.isStandInChat(title)
    }

    @discardableResult
    public mutating func takeName(_ new: String, instead was: String, settled: Bool) -> Bool {
        guard title == was, titleSource != NameSource.owner.rawValue, !new.isEmpty else { return false }
        title = new
        titleSource = (settled ? NameSource.ai : .draft).rawValue
        return true
    }
}

extension [ChatThread] {
    /// rocket-data's chat list, keeping names this phone knows that haven't been saved there yet.
    public func keepingNames(of local: [ChatThread]) -> [ChatThread] {
        let mine = Dictionary(local.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return map { saved in
            guard let l = mine[saved.id], l.titleSource != nil, saved.needsName, l.title != saved.title else { return saved }
            var c = saved
            c.title = l.title
            c.titleSource = l.titleSource
            return c
        }
    }
}
