import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Rule 56: OneProvider's errors, told apart.
public enum ProviderProblem: Equatable, Sendable {
    case balanceEmpty          // 429 insufficient_balance / insufficient_quota: never retry
    case rateLimited(retryAfter: Int?)
    case keyExpired            // 403 "API key expired"
    case keyInvalid            // 401
    case other(status: Int)

    public var friendly: FriendlyError {
        switch self {
        case .balanceEmpty:
            return FriendlyError("Your OneProvider balance is empty.", action: "Top up OneProvider")
        case .rateLimited:
            return FriendlyError("OneProvider asked Rocket to wait a moment.", action: "Try again shortly")
        case .keyExpired:
            return FriendlyError("Your OneProvider key has expired. You can extend it in OneProvider's cabinet.", action: "Paste a new key")
        case .keyInvalid:
            return FriendlyError("OneProvider didn't accept that key.", action: "Check the key")
        case .other:
            return FriendlyError("The AI service had a problem.", action: "Try again")
        }
    }

    public static func classify(status: Int, body: Data, headers: [String: String]) -> ProviderProblem? {
        if (200..<300).contains(status) { return nil }
        let obj = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
        let err = obj?["error"] as? [String: Any]
        let type = err?["type"] as? String
        let code = err?["code"] as? String
        let message = (err?["message"] as? String ?? "").lowercased()
        let h = Dictionary(uniqueKeysWithValues: headers.map { ($0.key.lowercased(), $0.value) })
        if status == 429 {
            if type == "insufficient_balance" || code == "insufficient_quota" || h["x-should-retry"] == "false" { return .balanceEmpty }
            return .rateLimited(retryAfter: h["retry-after"].flatMap { Int($0) })
        }
        if status == 403 && message.contains("expired") { return .keyExpired }
        if status == 401 { return .keyInvalid }
        return .other(status: status)
    }
}

public struct ProviderModel: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var contextLength: Int?
    public var price: ModelPrice?
    public var supportsTools: Bool?
    public var supportsVision: Bool?
    public var supportsImages: Bool?
    /// The company behind it, when the model list says (OpenAI-style `owned_by`).
    public var ownedBy: String?
    /// The effort levels the AI service says this model takes (OneProvider's `reasoning_efforts`), when it says.
    public var reasoningEfforts: [String]?

    public init(id: String, contextLength: Int? = nil, price: ModelPrice? = nil, supportsTools: Bool? = nil,
                supportsVision: Bool? = nil, supportsImages: Bool? = nil) {
        self.id = id; self.contextLength = contextLength; self.price = price
        self.supportsTools = supportsTools; self.supportsVision = supportsVision; self.supportsImages = supportsImages
    }
}

extension Array where Element == ProviderModel {
    /// Each model's effort levels, as the AI service lists them (for Thinking.choices).
    public var effortTable: [String: [String]] {
        Dictionary(compactMap { m in m.reasoningEfforts.flatMap { $0.isEmpty ? nil : (m.id, $0) } }, uniquingKeysWith: { a, _ in a })
    }
}

public enum ProviderPreset: String, Codable, CaseIterable, Sendable {
    case oneprovider, openrouter, anthropic, openai, google, custom

    public var title: String {
        switch self {
        case .oneprovider: return "OneProvider"
        case .openrouter: return "OpenRouter"
        case .anthropic: return "Anthropic"
        case .openai: return "OpenAI"
        case .google: return "Google"
        case .custom: return "Custom"
        }
    }

    /// Rule 10: OpenAI-style base URL used for the model list.
    public var modelsBaseURL: String? {
        switch self {
        case .oneprovider: return "https://api.oneprovider.dev/v1"
        case .openrouter: return "https://openrouter.ai/api/v1"
        case .anthropic: return "https://api.anthropic.com/v1"
        case .openai: return "https://api.openai.com/v1"
        case .google: return "https://generativelanguage.googleapis.com/v1beta/openai"
        case .custom: return nil
        }
    }
}

/// Reads the provider's model list (never sends a prompt, so it costs nothing; rule 12).
public struct ModelCatalog: Sendable {
    public var baseURL: String
    public var key: String
    public var transport: HTTPTransport

    public init(baseURL: String, key: String, transport: HTTPTransport = URLSessionTransport()) {
        self.baseURL = baseURL; self.key = key; self.transport = transport
    }

    public func fetch() async throws -> [ProviderModel] {
        if let bad = URLSafety.check(baseURL) { throw bad }
        var req = URLRequest(url: URL(string: baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/models")!)
        req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        req.setValue(key, forHTTPHeaderField: "x-api-key")
        req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        let r = try await transport.send(req)
        if let p = ProviderProblem.classify(status: r.status, body: r.body, headers: r.headers) { throw p.friendly }
        return Self.parse(r.body)
    }

    /// Accepts OpenAI-style {data:[...]} with optional context/pricing fields (OpenRouter style).
    public static func parse(_ data: Data) -> [ProviderModel] {
        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let list = obj["data"] as? [[String: Any]] else { return [] }
        return list.compactMap { m in
            guard let id = m["id"] as? String else { return nil }
            // Only real numbers: "nan" or "inf" in a price list would break every request that carries the price.
            func num(_ v: Any?) -> Double? {
                let d: Double? = (v as? Double) ?? (v as? Int).map(Double.init) ?? (v as? String).flatMap(Double.init)
                return d.flatMap { $0.isFinite ? $0 : nil }
            }
            let ctx = (m["context_length"] as? Int) ?? (m["context_window"] as? Int) ?? (m["max_context_length"] as? Int)
                ?? ((m["top_provider"] as? [String: Any])?["context_length"] as? Int)
            var price: ModelPrice?
            if let p = m["pricing"] as? [String: Any], let i = num(p["prompt"] ?? p["input"]), let o = num(p["completion"] ?? p["output"]) {
                // OpenRouter-style prices are per token; convert to per million.
                let scale = i < 0.01 ? 1_000_000.0 : 1.0
                price = ModelPrice(input: i * scale, output: o * scale,
                                   cacheWrite: num(p["input_cache_write"] ?? p["cache_write"]).map { $0 * scale },
                                   cacheRead: num(p["input_cache_read"] ?? p["cache_read"]).map { $0 * scale })
            }
            // OneProvider's /v1/models lists ids only: fill prices and context from its published catalog.
            let known = OneProviderCatalog.models[id]
            if price == nil, let i = known?.input, let o = known?.output { price = ModelPrice(input: i, output: o) }
            let caps = (m["capabilities"] as? [String: Any]) ?? [:]
            var pm = ProviderModel(id: id, contextLength: ctx ?? known?.context, price: price,
                                 supportsTools: caps["tools"] as? Bool, supportsVision: caps["vision"] as? Bool,
                                 supportsImages: caps["image_generation"] as? Bool)
            pm.ownedBy = (m["owned_by"] as? String) ?? (m["provider"] as? String) ?? (m["owner"] as? String)
            pm.reasoningEfforts = (m["reasoning_efforts"] as? [Any])?.compactMap { $0 as? String }
            return pm
        }
    }
}

/// GET /v1/dashboard/balance: the key's balance and when it runs out (keys last up to 90 days).
public struct KeyBalance: Equatable, Sendable {
    public var balanceUsd: Double?
    public var expiresAt: Date?
    public var isActive: Bool
    public init(balanceUsd: Double?, expiresAt: Date?, isActive: Bool) {
        self.balanceUsd = balanceUsd; self.expiresAt = expiresAt; self.isActive = isActive
    }

    public static func parse(_ data: Data) -> KeyBalance? {
        guard let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        let f = ISO8601DateFormatter()
        var exp = (o["expires_at"] as? String).flatMap { f.date(from: $0) }
        if exp == nil, let s = o["expires_at"] as? String {
            f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            exp = f.date(from: s)
        }
        let bal = (o["balance_usd"] as? Double) ?? (o["balance_usd"] as? Int).map(Double.init)
        return KeyBalance(balanceUsd: bal, expiresAt: exp, isActive: o["is_active"] as? Bool ?? true)
    }

    public static func fetch(key: String, transport: HTTPTransport = URLSessionTransport()) async throws -> KeyBalance? {
        var req = URLRequest(url: URL(string: "https://api.oneprovider.dev/v1/dashboard/balance")!)
        req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        let r = try await transport.send(req)
        if let p = ProviderProblem.classify(status: r.status, body: r.body, headers: r.headers) {
            if case .keyExpired = p { return KeyBalance(balanceUsd: nil, expiresAt: .distantPast, isActive: false) }
            throw p.friendly
        }
        return parse(r.body)
    }

    public func daysLeft(now: Date = Date()) -> Int? {
        expiresAt.map { Int(($0.timeIntervalSince(now) / 86_400).rounded(.down)) }
    }

    /// A week ahead, Rocket says so; after that, plainly that it has run out.
    public func warning(now: Date = Date()) -> String? {
        if let e = expiresAt, e <= now { return "Your OneProvider key has run out. Extend it or make a new one on the Keys page in OneProvider's cabinet, then paste it in Settings." }
        if !isActive { return "Your OneProvider key is paused or switched off in OneProvider's cabinet." }
        guard let e = expiresAt, let d = daysLeft(now: now), d < 7 else { return nil }
        let when = d == 0 ? "today" : d == 1 ? "tomorrow" : "in \(d) days"
        return "Your OneProvider key runs out \(when) (\(e.formatted(date: .abbreviated, time: .omitted))). Extend it on the Keys page in OneProvider's cabinet."
    }
}
