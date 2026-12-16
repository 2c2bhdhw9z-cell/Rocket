import Foundation

/// One way the AI can think: a label for the picker, the model id to ask for,
/// and the `reasoning_effort` value to send with it (nil when the model id itself carries it).
public struct ThinkingChoice: Equatable, Sendable {
    public let label: String
    public let modelId: String
    public let effort: String?
}

/// How hard the AI thinks. Each model shows the levels it really takes, from the first source that knows:
/// 1. OneProvider's own model list (`reasoning_efforts`, e.g. DeepSeek V4: low, high, max; Grok 4.7: up to xhigh).
/// 2. OpenAI's models (GPT-6 family: low to max), from the AI SDK's per-model table (ThinkingTable.swift).
/// 3. Claude's `output_config.effort` levels, from Anthropic's Effort page.
/// 4. DeepSeek's own V4 / V4.1 models: low, high and max (its Thinking Mode guide; medium and xhigh only map to high).
/// 5. Older Claude models without effort think when you ask for their `-thinking` model id (Standard / Thinking).
/// 6. Any other model gets Low, Medium and High, the levels OpenAI-style services take.
public enum Thinking {
    static let order = ["minimal", "low", "medium", "high", "xhigh", "max"]
    static let names = ["minimal": "Minimal", "low": "Low", "medium": "Medium", "high": "High", "xhigh": "X-High", "max": "Max"]

    /// DeepSeek's own V4 models (not the uncensored or experimental copies).
    static func deepSeekEfforts(_ id: String) -> [String]? {
        id.range(of: #"^deepseek-v4(\.\d+)?-(flash|pro)(-\d{4})?$"#, options: .regularExpression) != nil ? ["low", "high", "max"] : nil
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
            order.filter(efforts.contains).compactMap { e in names[e].map { ThinkingChoice(label: $0, modelId: b, effort: e) } }
        }
        if let e = listed[b] ?? listed[plain], make(e).count >= 2 { return make(e) }
        if let e = openAIEfforts[plain] ?? claudeEfforts(plain) ?? deepSeekEfforts(plain) { return make(e) }
        let thinking = b + "-thinking"
        if catalog.contains(thinking) {
            return [ThinkingChoice(label: "Standard", modelId: b, effort: nil),
                    ThinkingChoice(label: "Thinking", modelId: thinking, effort: nil)]
        }
        return make(["low", "medium", "high"])
    }

    /// The choice in use: the remembered label if this model has it (an old "Max" means its top level), otherwise
    /// the model's own default (Medium for OpenAI; High for Claude, Medium on Opus 5.5 and Haiku 5.5; High for
    /// DeepSeek, which has no Medium; for a `-thinking` twin, whichever id was picked).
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
        return c.first(where: { $0.effort == "medium" }) ?? c.first(where: { $0.effort == "high" }) ?? c.first
    }

    /// Model ids worth listing in the picker: a `-thinking` twin is hidden when its plain model is listed,
    /// because the thinking control switches between them.
    public static func listed(_ ids: [String]) -> [String] {
        let all = Set(ids)
        return ids.filter { !($0.hasSuffix("-thinking") && all.contains(base($0))) }
    }
}
