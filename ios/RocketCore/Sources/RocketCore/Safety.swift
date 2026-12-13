import Foundation

/// Rule 11: custom base URLs must be https and must not point at private, loopback or link-local addresses.
public enum URLSafety {
    public static func check(_ string: String) -> FriendlyError? {
        guard let url = URL(string: string.trimmingCharacters(in: .whitespaces)), let host = url.host?.lowercased() else {
            return FriendlyError("That doesn't look like a web address.", action: "Check the address")
        }
        guard url.scheme?.lowercased() == "https" else {
            return FriendlyError("Only secure (https) addresses are allowed.", action: "Use an https address")
        }
        if isPrivateHost(host) {
            return FriendlyError("That address points inside a private network, which Rocket doesn't allow.", action: "Use a public address")
        }
        return nil
    }

    public static func isPrivateHost(_ rawHost: String) -> Bool {
        let host = rawHost.trimmingCharacters(in: CharacterSet(charactersIn: "[]")).lowercased()
        if host == "localhost" || host.hasSuffix(".localhost") || host.hasSuffix(".local") || host.hasSuffix(".internal") { return true }
        let parts = host.split(separator: ".").compactMap { Int($0) }
        if parts.count == 4 && host.split(separator: ".").count == 4 {
            let (a, b) = (parts[0], parts[1])
            if a == 10 || a == 127 || a == 0 { return true }
            if a == 169 && b == 254 { return true }
            if a == 172 && (16...31).contains(b) { return true }
            if a == 192 && b == 168 { return true }
            if a == 100 && (64...127).contains(b) { return true }
            return false
        }
        if host.contains(":") {
            if host == "::1" || host == "::" { return true }
            if host.hasPrefix("fe8") || host.hasPrefix("fe9") || host.hasPrefix("fea") || host.hasPrefix("feb") { return true }
            if host.hasPrefix("fc") || host.hasPrefix("fd") { return true }
            if host.hasPrefix("::ffff:") { return isPrivateHost(String(host.dropFirst(7))) }
        }
        return false
    }
}

/// Rule 1 and 16: scrub anything that looks like a secret before saving or sending text.
public enum SecretScrubber {
    static let patterns: [String] = [
        #"sk-[A-Za-z0-9_\-]{16,}"#,                 // OpenAI / OneProvider style
        #"sk-ant-[A-Za-z0-9_\-]{16,}"#,              // Anthropic
        #"gh[pousr]_[A-Za-z0-9]{20,}"#,               // GitHub tokens
        #"github_pat_[A-Za-z0-9_]{20,}"#,
        #"e2b_[A-Za-z0-9]{20,}"#,                     // E2B
        #"AIza[0-9A-Za-z_\-]{30,}"#,                  // Google
        #"sbp_[A-Za-z0-9]{20,}"#,                     // Supabase access token
        #"eyJ[A-Za-z0-9_\-]{10,}\.[A-Za-z0-9_\-]{10,}\.[A-Za-z0-9_\-]{10,}"#, // JWTs
        #"-----BEGIN [A-Z ]*PRIVATE KEY-----[\s\S]*?-----END [A-Z ]*PRIVATE KEY-----"#,
        #"(?i)(api[_-]?key|secret|password|token)\s*[:=]\s*['"]?[A-Za-z0-9_\-\.]{12,}"#,
    ]

    public static func scrub(_ text: String) -> String {
        var out = text
        for p in patterns {
            guard let re = try? NSRegularExpression(pattern: p) else { continue }
            out = re.stringByReplacingMatches(in: out, range: NSRange(out.startIndex..., in: out), withTemplate: "[secret removed]")
        }
        return out
    }

    public static func containsSecret(_ text: String) -> Bool { scrub(text) != text }
}
