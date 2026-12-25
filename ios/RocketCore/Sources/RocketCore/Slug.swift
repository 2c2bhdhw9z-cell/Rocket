import Foundation

public enum Slug {
    /// Only names Rocket itself makes (the build computer's rule too): a-z, 0-9 and dashes. Checked before anything is erased.
    public static func isSafe(_ slug: String) -> Bool {
        slug.range(of: "^[a-z0-9][a-z0-9-]{0,60}$", options: .regularExpression) == slug.startIndex..<slug.endIndex && !slug.isEmpty
    }

    /// "My Club App!" -> "my-club-app". Never empty.
    public static func make(_ name: String) -> String {
        let lowered = name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .init(identifier: "en_US")).lowercased()
        var out = ""
        var lastDash = false
        for ch in lowered.unicodeScalars {
            if CharacterSet.alphanumerics.contains(ch) && ch.isASCII {
                out.unicodeScalars.append(ch)
                lastDash = false
            } else if !lastDash && !out.isEmpty {
                out.append("-")
                lastDash = true
            }
        }
        while out.hasSuffix("-") { out.removeLast() }
        if out.count > 40 { out = String(out.prefix(40)); while out.hasSuffix("-") { out.removeLast() } }
        return out.isEmpty ? "app" : out
    }

    /// The private repository name for a project: rocket-p-<slug>.
    public static func repoName(for slug: String) -> String { "rocket-p-\(slug)" }

    /// If a repo name is taken, add a suffix (rule 50): x, x-2, x-3 ...
    public static func uniqueRepoName(base: String, taken: Set<String>) -> String {
        if !taken.contains(base.lowercased()) { return base }
        var n = 2
        while taken.contains("\(base)-\(n)".lowercased()) { n += 1 }
        return "\(base)-\(n)"
    }
}
