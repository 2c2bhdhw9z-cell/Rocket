import Foundation

/// Role routing defaults (rule 13): the builder starts on a mid-priced model, a top model is opt-in.
public enum ModelPick {
    static let midHints = ["sonnet", "gpt-5-mini", "gpt-5.1-mini", "gemini-3-flash", "gemini-2.5-flash", "mini"]
    static let cheapHints = ["haiku", "nano", "flash-lite", "flash", "mini"]

    public static func builder(from models: [ProviderModel]) -> ProviderModel? {
        pick(models, hints: midHints, minContext: Compaction.minimumContextToBuild)
    }

    public static func cheap(from models: [ProviderModel]) -> ProviderModel? {
        pick(models, hints: cheapHints, minContext: 0)
    }

    static func pick(_ models: [ProviderModel], hints: [String], minContext: Int) -> ProviderModel? {
        let usable = models.filter { ($0.contextLength ?? Compaction.defaultContext) >= minContext && $0.supportsTools != false }
        for h in hints {
            if let m = usable.filter({ $0.id.lowercased().contains(h) }).sorted(by: { $0.id > $1.id }).first { return m }
        }
        return usable.first
    }
}

/// Friendly names for model ids: "anthropic/claude-sonnet-4.5" → "Claude Sonnet 4.5".
public enum ModelName {
    static let upper: Set<String> = ["gpt", "glm", "ai", "r1", "v3", "v4", "o1", "o3", "o4"]

    public static func pretty(_ id: String) -> String {
        if let name = OneProviderCatalog.models[id]?.name { return name.replacingOccurrences(of: #" \d{8}(?= |$)"#, with: "", options: .regularExpression) }
        let last = id.split(separator: "/").last.map(String.init) ?? id
        let words = last.replacingOccurrences(of: "_", with: "-").split(separator: "-").map(String.init)
        var out: [String] = []
        for w in words where !w.isEmpty {
            let l = w.lowercased()
            if l.count == 8, Int(l) != nil { continue }           // dates like 20250929
            if l == "latest" || l == "preview" && out.count > 2 { continue }
            if upper.contains(l) { out.append(l.uppercased()); continue }
            if let first = l.first, first.isNumber { out.append(l); continue }
            out.append(l.prefix(1).uppercased() + l.dropFirst())
        }
        // "4 5" is a version: "4.5".
        var merged: [String] = []
        for w in out {
            if let prev = merged.last, prev.allSatisfy(\.isNumber), w.allSatisfy(\.isNumber), w.count <= 2 { merged[merged.count - 1] = "\(prev).\(w)" }
            else { merged.append(w) }
        }
        out = merged
        // "GPT 5" reads as "GPT-5".
        if out.count >= 2, out[0] == "GPT" { out[0] = "GPT-\(out[1])"; out.remove(at: 1) }
        return out.isEmpty ? id : out.joined(separator: " ")
    }

    /// The company behind each id prefix: every model lands under one properly named company.
    static let makers: [(prefix: String, name: String)] = [
        ("claude", "Anthropic"), ("anthropic", "Anthropic"),
        ("gpt", "OpenAI"), ("openai", "OpenAI"), ("o1", "OpenAI"), ("o3", "OpenAI"), ("o4", "OpenAI"), ("chatgpt", "OpenAI"), ("dall-e", "OpenAI"), ("whisper", "OpenAI"),
        ("gemini", "Google"), ("gemma", "Google"), ("google", "Google"), ("imagen", "Google"), ("veo", "Google"),
        ("grok", "xAI"), ("xai", "xAI"), ("x-ai", "xAI"),
        ("deepseek", "DeepSeek"),
        ("qwen", "Qwen"), ("qwq", "Qwen"), ("alibaba", "Qwen"),
        ("glm", "Zhipu GLM"), ("zhipu", "Zhipu GLM"), ("z-ai", "Zhipu GLM"), ("zai", "Zhipu GLM"),
        ("kimi", "Moonshot (Kimi)"), ("moonshot", "Moonshot (Kimi)"),
        ("minimax", "MiniMax"), ("abab", "MiniMax"),
        ("mimo", "Xiaomi MiMo"), ("xiaomi", "Xiaomi MiMo"),
        ("kling", "Kling"), ("kuaishou", "Kling"),
        ("llama", "Meta"), ("meta", "Meta"),
        ("mistral", "Mistral"), ("codestral", "Mistral"), ("magistral", "Mistral"), ("devstral", "Mistral"), ("pixtral", "Mistral"),
        ("command", "Cohere"), ("cohere", "Cohere"),
        ("ernie", "Baidu"), ("doubao", "ByteDance"), ("seed", "ByteDance"), ("hunyuan", "Tencent"),
        ("nova", "Amazon"), ("phi", "Microsoft"), ("sonar", "Perplexity"),
    ]

    /// Who makes it: the id's prefix, else the model list's owner field when it names a known company.
    /// Never the model's own name; an unknown one goes under "Other".
    public static func maker(_ id: String, ownedBy: String? = nil) -> String {
        func lookup(_ s: String) -> String? {
            let l = s.lowercased()
            let parts = l.split(separator: "/").map(String.init)
            for p in parts.reversed() + [l] {
                if let hit = makers.first(where: { p == $0.prefix || p.hasPrefix($0.prefix + "-") || p.hasPrefix($0.prefix + ".") || (p.hasPrefix($0.prefix) && p.dropFirst($0.prefix.count).first.map { $0.isNumber } == true) }) { return hit.name }
            }
            return nil
        }
        // The id first: a proxy's list often says "openai" or "system" as the owner of every model.
        if let n = lookup(id) { return n }
        // Owner names run on ("moonshotai", "mistralai", "deepseek-ai"): a plain prefix is enough there.
        if let o = ownedBy?.lowercased(), let n = lookup(o) ?? makers.first(where: { $0.prefix.count >= 3 && o.hasPrefix($0.prefix) })?.name { return n }
        let l = id.lowercased()
        if let hit = makers.first(where: { l.contains($0.prefix) && $0.prefix.count >= 4 }) { return hit.name }
        return "Other"
    }

    /// The version numbers in an id ("gpt-6.2-sol" → [6, 2]), dates and build numbers left out: newest sorts first.
    public static func version(_ id: String) -> [Int] {
        let last = id.split(separator: "/").last.map(String.init) ?? id
        var out: [Int] = [], cur = ""
        for ch in last + " " {
            if ch.isNumber { cur.append(ch) } else {
                if !cur.isEmpty, cur.count <= 3, let n = Int(cur) { out.append(n) }
                cur = ""
            }
        }
        return out
    }

    /// Newest first: higher version, then the name.
    public static func newestFirst(_ a: String, _ b: String) -> Bool {
        let va = version(a), vb = version(b)
        if va != vb { return va.lexicographicallyPrecedes(vb) == false }
        return pretty(a) < pretty(b)
    }

    /// The order company sections appear in.
    public static let makerOrder = ["Anthropic", "OpenAI", "Google", "xAI", "DeepSeek", "Qwen", "Moonshot (Kimi)", "Zhipu GLM", "MiniMax", "Xiaomi MiMo", "Kling", "Meta", "Mistral"]

    /// The picker's sections: company → models, newest first.
    public struct Section: Identifiable, Sendable {
        public let maker: String
        public let models: [ProviderModel]
        public var id: String { maker }
    }

    public static func grouped(_ models: [ProviderModel]) -> [Section] {
        let g = Dictionary(grouping: models) { maker($0.id, ownedBy: $0.ownedBy) }
        let keys = g.keys.sorted { (makerOrder.firstIndex(of: $0) ?? (($0 == "Other") ? 999 : 99), $0) < (makerOrder.firstIndex(of: $1) ?? (($1 == "Other") ? 999 : 99), $1) }
        return keys.map { k in Section(maker: k, models: (g[k] ?? []).sorted { newestFirst($0.id, $1.id) }) }
    }

    /// The company's monochrome mark in the app's assets (lobehub/lobe-icons, MIT); nil means a monogram.
    public static let logos: [String: String] = [
        "Anthropic": "logo-anthropic", "OpenAI": "logo-openai", "Google": "logo-gemini", "xAI": "logo-xai",
        "DeepSeek": "logo-deepseek", "Qwen": "logo-qwen", "Moonshot (Kimi)": "logo-kimi", "Zhipu GLM": "logo-zai",
        "MiniMax": "logo-minimax", "Xiaomi MiMo": "logo-xiaomimimo", "Kling": "logo-kling", "Meta": "logo-meta",
        "Mistral": "logo-mistral", "Cohere": "logo-cohere", "Baidu": "logo-baidu", "ByteDance": "logo-bytedance",
        "Tencent": "logo-hunyuan", "Amazon": "logo-nova", "Microsoft": "logo-microsoft", "Perplexity": "logo-perplexity",
    ]
}
