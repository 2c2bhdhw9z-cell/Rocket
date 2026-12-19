import Foundation

/// The context meter and what the chat shows and sends: hidden messages left out, a compacted
/// start shown as one summary row.
public enum ChatContext {
    /// The meter turns orange and the chat suggests Compact from here.
    public static let warnAt = 0.85
    /// The chat compacts on its own from here, after a reply.
    public static let autoCompactAt = 0.80
    /// Compact keeps this many of the latest owner/AI messages as they are.
    public static let keepRecent = 6

    /// The messages on screen and sent with the next one.
    public static func visible(_ messages: [ChatMessage], chat: ChatThread?) -> [ChatMessage] {
        let hidden = Set(chat?.hidden ?? [])
        var list = messages.filter { !hidden.contains($0.id) }
        if let through = chat?.compactedThrough, let summary = chat?.compactSummary,
           let i = list.firstIndex(where: { $0.id == through }) {
            let first = list[...i].first
            let row = ChatMessage(id: "compact-\(through)", threadId: first?.threadId ?? "", parentId: nil, role: .summary,
                                  provenance: .agent, text: "Earlier messages summed up.\n\n\(summary)", createdAt: first?.createdAt ?? Date())
            // A carried-over summary from a continued chat is part of what got summed up.
            list = [row] + list[list.index(after: i)...]
        }
        return list
    }

    /// The part Compact sums up (everything before the last `keep` owner/AI messages) and the id it ends at.
    public static func compactable(_ visible: [ChatMessage], keep: Int = keepRecent) -> (older: [ChatMessage], throughId: String)? {
        let talk = visible.indices.filter { [.owner, .assistant].contains(visible[$0].role) }
        guard talk.count > keep else { return nil }
        let cut = talk[talk.count - keep]
        let older = Array(visible[..<cut]).filter { [.owner, .assistant, .summary].contains($0.role) }
        guard let last = older.last(where: { !$0.id.hasPrefix("compact-") }) else { return nil }
        return (older, last.id)
    }

    /// Tokens the next message carries: the API's own count from the last reply plus an estimate for
    /// messages since; with no measurement, an estimate of the chat plus the parts sent every time.
    public static func used(measured: Int?, measuredCount: Int, visible: [ChatMessage], fixedParts: Int) -> (tokens: Int, measured: Bool) {
        if let measured, measuredCount <= visible.count {
            let since = visible[measuredCount...].map(\.text).joined(separator: "\n")
            return (measured + (since.isEmpty ? 0 : Compaction.estimateTokens(since)), true)
        }
        let text = visible.map(\.text).joined(separator: "\n")
        return (Compaction.estimateTokens(text) + fixedParts, false)
    }

    public static func fraction(used: Int, window: Int) -> Double {
        guard window > 0 else { return 1 }
        return min(1, max(0, Double(used) / Double(window)))
    }

    /// The model's context window: OneProvider's list, else its published catalog, else 128K.
    public static func window(model id: String?, listed: [ProviderModel]) -> Int {
        guard let id else { return Compaction.defaultContext }
        let base = Thinking.base(id)
        // A model from a provider connected through Fly.io: its own list first, then what the same model reads elsewhere.
        let plain = FlyModels.split(base)?.model
        return listed.first { $0.id == id }?.contextLength ?? listed.first { $0.id == base }?.contextLength
            ?? OneProviderCatalog.models[id]?.context ?? OneProviderCatalog.models[base]?.context
            ?? plain.flatMap { OneProviderCatalog.models[$0]?.context } ?? Compaction.defaultContext
    }

    /// "12.4K", "1M": short token counts for the meter.
    public static func short(_ n: Int) -> String {
        if n >= 1_000_000 { let v = Double(n) / 1_000_000; return v == v.rounded() ? "\(Int(v))M" : String(format: "%.1fM", v) }
        if n >= 10_000 { return "\(Int((Double(n) / 1000).rounded()))K" }
        if n >= 1_000 { return String(format: "%.1fK", Double(n) / 1000) }
        return "\(n)"
    }
}

/// A reply split into prose and fenced code blocks, so each block gets its own Copy button.
public enum MessageSegment: Equatable, Sendable {
    case text(String)
    case code(language: String, code: String)

    public static func split(_ s: String) -> [MessageSegment] {
        var out: [MessageSegment] = []
        var prose: [String] = [], code: [String] = []
        var lang: String? = nil
        func flushProse() {
            let t = prose.joined(separator: "\n").trimmingCharacters(in: .newlines)
            if !t.isEmpty { out.append(.text(t)) }
            prose = []
        }
        for line in s.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") {
                if let l = lang {
                    out.append(.code(language: l, code: code.joined(separator: "\n"))); code = []; lang = nil
                } else {
                    flushProse(); lang = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                }
            } else if lang != nil { code.append(line) } else { prose.append(line) }
        }
        if let l = lang { out.append(.code(language: l, code: code.joined(separator: "\n"))) } // an unfinished block still shows as code
        flushProse()
        return out
    }
}
