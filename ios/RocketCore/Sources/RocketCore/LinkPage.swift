import Foundation

/// A web address the owner put on the Canvas, and what its page says about itself.
public enum LinkPage {
    /// The address, when that's all there is in what was written: "league.example.com/table", "https://…". A note stays a note.
    public static func address(in text: String) -> URL? {
        let s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard s.range(of: #"^(https?://)?([\p{L}\d-]+\.)+\p{L}{2,}(:\d+)?([/?#]\S*)?$"#, options: [.regularExpression, .caseInsensitive]) != nil else { return nil }
        let url = URL(string: s.range(of: "^https?://", options: [.regularExpression, .caseInsensitive]) == nil ? "https://\(s)" : s)
        return url?.host == nil ? nil : url
    }

    /// The page's name and the address of the picture it shows when it's shared.
    public static func read(_ html: String, at page: URL) -> (title: String?, picture: URL?) {
        let head = String(html.prefix(300_000))
        var said: [String: String] = [:]
        for tag in matches(#"<meta\b[^>]*>"#, head) {
            guard let key = attribute("property", tag) ?? attribute("name", tag), let value = attribute("content", tag) else { continue }
            if said[key.lowercased()] == nil { said[key.lowercased()] = value }
        }
        let named = said["og:title"] ?? matches(#"<title\b[^>]*>[\s\S]*?</title>"#, head).first?
            .replacingOccurrences(of: "<[^>]*>", with: "", options: .regularExpression)
        let title = named.map { plain($0).split(whereSeparator: \.isWhitespace).joined(separator: " ") }.flatMap { $0.isEmpty ? nil : String($0.prefix(80)) }
        let picture = (said["og:image:secure_url"] ?? said["og:image"] ?? said["twitter:image"])
            .flatMap { URL(string: plain($0).trimmingCharacters(in: .whitespaces), relativeTo: page)?.absoluteURL }
        return (title, picture)
    }

    private static func matches(_ pattern: String, _ s: String) -> [String] {
        guard let r = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return [] }
        return r.matches(in: s, range: NSRange(s.startIndex..., in: s)).compactMap { Range($0.range, in: s).map { String(s[$0]) } }
    }

    private static func attribute(_ name: String, _ tag: String) -> String? {
        guard let r = try? NSRegularExpression(pattern: #"\b\#(name)\s*=\s*(?:"([^"]*)"|'([^']*)')"#, options: .caseInsensitive),
              let m = r.firstMatch(in: tag, range: NSRange(tag.startIndex..., in: tag)) else { return nil }
        return [1, 2].compactMap { Range(m.range(at: $0), in: tag) }.first.map { String(tag[$0]) }
    }

    /// "Town &amp; Country" as it reads.
    private static func plain(_ s: String) -> String {
        var out = s
        for (code, sign) in [("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&#x27;", "'"), ("&apos;", "'"), ("&nbsp;", " "), ("&ndash;", "–"), ("&mdash;", "—"), ("&amp;", "&")] {
            out = out.replacingOccurrences(of: code, with: sign, options: .caseInsensitive)
        }
        return out
    }
}
