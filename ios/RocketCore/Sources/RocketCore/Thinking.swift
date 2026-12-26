import Foundation

/// One way the AI can think: a label for the picker, the model id to ask for,
/// and the `reasoning_effort` value to send with it (nil when the model id itself carries it).
public struct ThinkingChoice: Equatable, Sendable {
    public let label: String
    public let modelId: String
    public let effort: String?
}

/// How hard the AI thinks. Each model shows only the settings that really behave differently, from the first source that knows:
/// 1. OpenAI's models (GPT-6 family: low to max), from the AI SDK's per-model table (ThinkingTable.swift).
/// 2. Claude's `output_config.effort` levels, from Anthropic's Effort page.
/// 3. The other makers' own documentation (`makers`, below).
/// 4. OneProvider's own model list (`reasoning_efforts`).
/// 5. Older Claude models without effort think when you ask for their `-thinking` model id (Standard / Thinking).
/// 6. Any other model gets Low, Medium and High, the levels OpenAI-style services take.
public enum Thinking {
    static let order = ["none", "minimal", "low", "medium", "high", "xhigh", "max"]
    static let names = ["none": "Off", "minimal": "Minimal", "low": "Low", "medium": "Medium", "high": "High", "xhigh": "X-High", "max": "Max"]

    /// What the other makers document, checked 16 Dec 2026: the levels (in order) and what the model does when none is sent.
    /// Aliases that behave like another level are left out (DeepSeek runs Medium and X-High as High).
    static let makers: [(pattern: String, efforts: [String], standard: String)] = [
        // DeepSeek's Thinking Mode guide: thinking on/off, effort low / high / max, default high.
        (#"^deepseek-v4(\.\d+)?-(flash|pro)(-\d{4})?$"#, ["none", "low", "high", "max"], "high"),
        // Kimi's reasoning-effort guide: always thinks; low / high / max, default max.
        (#"^kimi-k3(\.\d+)?(-pro)?$"#, ["low", "high", "max"], "max"),
        // Z.ai's thinking guide: low / high / max on GLM-5.4, 5.3 and 5.3 Flash; GLM-5.2 has no low. Default max.
        (#"^glm-5\.(3|4)(-flash)?$"#, ["low", "high", "max"], "max"),
        (#"^glm-5\.2$"#, ["high", "max"], "max"),
        // MiniMax's Responses reference: always thinks; low to max, default max.
        (#"^minimax-(m4|m3\.1-flash)$"#, ["low", "medium", "high", "xhigh", "max"], "max"),
        // xAI (Amazon Bedrock and Cloudflare model cards): Grok 4.6 and 4.7 low to xhigh, Grok 4.5 low to high.
        (#"^grok-4\.(6|7)$"#, ["low", "medium", "high", "xhigh"], "high"),
        (#"^grok-4\.5$"#, ["low", "medium", "high"], "high"),
        // Google: Gemini 4 Neon and Hydrogen low to xhigh (default high); Carbon, Argon and 3.8 Flash low to high;
        // 3.6 Flash minimal to high (default medium).
        (#"^gemini-4-(neon|hydrogen)$"#, ["low", "medium", "high", "xhigh"], "high"),
        (#"^gemini-(4-(carbon|argon)|3\.8-flash)$"#, ["low", "medium", "high"], "high"),
        (#"^gemini-3\.6-flash(-tiered)?$"#, ["minimal", "low", "medium", "high"], "medium"),
        // Qwen 3.8 Max takes seven names but they act as four settings: off, low, medium, and high (xhigh and max act as high).
        (#"^qwen3\.8-max$"#, ["none", "low", "medium", "high"], "high"),
        // Xiaomi's MiMo docs: thinking off or on; every level besides none acts the same.
        (#"^mimo-v2\.6-(pro|flash)$"#, ["none", "high"], "high"),
    ]

    static func maker(_ id: String) -> (efforts: [String], standard: String)? {
        makers.first { id.range(of: $0.pattern, options: .regularExpression) != nil }.map { ($0.efforts, $0.standard) }
    }

    /// Claude models with Anthropic's effort parameter (platform.claude.com/docs/en/build-with-claude/effort, 30 Nov 2026).
    /// All take low/medium/high; every one but Opus 4.5 also takes max.
    static let claudeWithMax: Set<String> = [
        "claude-fable-5-2", "claude-fable-5-1", "claude-fable-5", "claude-mythos-5-2", "claude-mythos-5-1", "claude-mythos-5",
        "claude-mythos-preview", "claude-opus-5-5", "claude-opus-5", "claude-opus-4-8", "claude-opus-4-7", "claude-opus-4-6",
        "claude-sonnet-5-5", "claude-sonnet-5", "claude-sonnet-4-6", "claude-haiku-5-5",
    ]
    static let claudeNoMax: Set<String> = ["claude-opus-4-5", "claude-opus-4-5-20251101"]
    /// The ones that also take xhigh (same page, 10 Dec 2026). Not every model with max has it.
    static let claudeWithXHigh: Set<String> = [
        "claude-fable-5-2", "claude-fable-5-1", "claude-fable-5", "claude-mythos-5-2", "claude-mythos-5-1", "claude-mythos-5",
        "claude-opus-5-5", "claude-opus-5", "claude-opus-4-8", "claude-opus-4-7", "claude-sonnet-5-5", "claude-sonnet-5", "claude-haiku-5-5",
    ]

    /// The Claude effort levels a model takes, or nil when it has no effort parameter.
    static func claudeEfforts(_ id: String) -> [String]? {
        if claudeWithMax.contains(id) {
            return claudeWithXHigh.contains(id) ? ["low", "medium", "high", "xhigh", "max"] : ["low", "medium", "high", "max"]
        }
        if claudeNoMax.contains(id) { return ["low", "medium", "high"] }
        return nil
    }

    /// The model without a `-thinking` ending (and the id the picker should show).
    public static func base(_ id: String) -> String {
        id.hasSuffix("-thinking") ? String(id.dropLast("-thinking".count)) : id
    }

    /// The choices for a model, given every model id the AI service lists and the levels it lists for some of them.
    /// Never empty for a listed model.
    public static func choices(for id: String, catalog: [String], listed: [String: [String]] = [:]) -> [ThinkingChoice] {
        let b = base(id)
        let plain = b.split(separator: "/").last.map(String.init) ?? b
        func make(_ efforts: [String]) -> [ThinkingChoice] {
            let kept = order.filter(efforts.contains)
            // A model that is only off or on says On, not High.
            let onOff = kept == ["none", "high"]
            return kept.compactMap { e in (onOff && e == "high" ? "On" : names[e]).map { ThinkingChoice(label: $0, modelId: b, effort: e) } }
        }
        if let e = openAIEfforts[plain] ?? claudeEfforts(plain) ?? maker(plain)?.efforts { return make(e) }
        if let e = listed[b] ?? listed[plain], make(e).count >= 2 { return make(e) }
        let thinking = b + "-thinking"
        if catalog.contains(thinking) {
            return [ThinkingChoice(label: "Standard", modelId: b, effort: nil),
                    ThinkingChoice(label: "Thinking", modelId: thinking, effort: nil)]
        }
        return make(["low", "medium", "high"])
    }

    /// The lowest level a model takes, for small jobs like naming (nil when it has no levels).
    public static func lightest(for id: String, catalog: [String], listed: [String: [String]] = [:]) -> String? {
        choices(for: id, catalog: catalog, listed: listed).first?.effort
    }

    /// The choice in use: the remembered label if this model has it (an old "Max" means its top level), otherwise
    /// what the model does when nothing is sent (Medium for OpenAI; High for Claude, Medium on Opus 5.5 and Haiku 5.5;
    /// each other maker's documented default; for a `-thinking` twin, whichever id was picked).
    public static func resolve(model id: String, catalog: [String], remembered: String?, listed: [String: [String]] = [:]) -> ThinkingChoice? {
        let c = choices(for: id, catalog: catalog, listed: listed)
        guard !c.isEmpty else { return nil }
        if let r = remembered, let hit = c.first(where: { $0.label == r }) { return hit }
        if remembered == "Max", c.contains(where: { $0.effort != nil }) { return c.last }
        if let exact = c.first(where: { $0.modelId == id && $0.effort == nil }) { return exact }
        let plain = base(id).split(separator: "/").last.map(String.init) ?? id
        if claudeEfforts(plain) != nil {
            let def = ["claude-opus-5-5", "claude-haiku-5-5"].contains(plain) ? "medium" : "high"
            return c.first(where: { $0.effort == def }) ?? c.first
        }
        if let m = maker(plain), let hit = c.first(where: { $0.effort == m.standard }) { return hit }
        return c.first(where: { $0.effort == "medium" }) ?? c.first(where: { $0.effort == "high" }) ?? c.first
    }

    /// Model ids worth listing in the picker: a `-thinking` twin is hidden when its plain model is listed,
    /// because the thinking control switches between them.
    public static func listed(_ ids: [String]) -> [String] {
        let all = Set(ids)
        return ids.filter { !($0.hasSuffix("-thinking") && all.contains(base($0))) }
    }
}
