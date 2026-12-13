import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// One more place Rocket can get AI from (plan: several AI connections). The key itself is locked away in the
/// Keychain and as an E2B Secret that E2B adds on the way out; only the name and address are saved.
public struct AIConnection: Codable, Equatable, Identifiable, Hashable, Sendable {
    public enum Preset: String, Codable, CaseIterable, Sendable { case openrouter, anthropic, custom }
    public enum Wire: String, Codable, CaseIterable, Sendable { case openai, anthropic }

    public var id: String
    public var preset: Preset
    public var name: String
    public var baseURL: String
    public var wire: Wire

    // "baseUrl" so the snake_case file key base_url reads back.
    enum CodingKeys: String, CodingKey { case id, preset, name, baseURL = "baseUrl", wire }

    public init(id: String, preset: Preset, name: String, baseURL: String, wire: Wire) {
        self.id = id; self.preset = preset; self.name = name; self.baseURL = baseURL; self.wire = wire
    }

    public static func make(_ preset: Preset, name: String? = nil, baseURL: String? = nil, wire: Wire = .openai, id: String = UUID().uuidString.lowercased()) -> AIConnection {
        switch preset {
        case .openrouter: return AIConnection(id: "openrouter", preset: .openrouter, name: "OpenRouter", baseURL: "https://openrouter.ai/api/v1", wire: .openai)
        case .anthropic: return AIConnection(id: "anthropic", preset: .anthropic, name: "Anthropic", baseURL: "https://api.anthropic.com/v1", wire: .anthropic)
        case .custom:
            return AIConnection(id: "custom-" + String(id.prefix(8)), preset: .custom, name: (name?.isEmpty == false ? name! : "Custom"),
                                baseURL: Self.clean(baseURL ?? ""), wire: wire)
        }
    }

    static func clean(_ s: String) -> String {
        var t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        while t.hasSuffix("/") { t.removeLast() }
        return t
    }

    public var host: String? { URL(string: baseURL)?.host?.lowercased() }
    /// Only https addresses with a real host (no IP literals or local names): the key goes nowhere else.
    public var isValid: Bool {
        guard let u = URL(string: baseURL), u.scheme == "https", let h = u.host, h.contains("."),
              h.range(of: "^[0-9.]+$", options: .regularExpression) == nil, h != "localhost" else { return false }
        return true
    }

    public var secretName: String { "rocket_ai_" + id.replacingOccurrences(of: "-", with: "_") }
    /// How the key rides: Anthropic's own x-api-key, everyone else a Bearer token.
    public var keyHeader: (name: String, prefix: String) { wire == .anthropic ? ("x-api-key", "") : ("Authorization", "Bearer ") }
    public var egress: IntegrationSecret? {
        host.map { IntegrationSecret(host: $0, header: keyHeader.name, secretName: secretName, prefix: keyHeader.prefix) }
    }

    /// What the build computer gets: where to send requests and in which shape (never the key).
    public var workerJSON: [String: Any] {
        ["id": id, "preset": preset.rawValue, "protocol": wire.rawValue, "baseURL": baseURL]
    }

    /// The check when a key is added: list the models with that key, straight from the phone.
    public func testRequest(key: String) -> URLRequest {
        var r = URLRequest(url: URL(string: baseURL + "/models")!)
        r.timeoutInterval = 20
        if wire == .anthropic {
            r.setValue(key, forHTTPHeaderField: "x-api-key")
            r.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        } else {
            r.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        }
        return r
    }

    public enum TestResult: Equatable, Sendable { case ok(models: [String]), refused, failed(String) }

    public static func readTest(status: Int, body: Data) -> TestResult {
        if status == 401 || status == 403 { return .refused }
        guard (200..<300).contains(status) else { return .failed("HTTP \(status)") }
        let o = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
        let ids = ((o?["data"] as? [[String: Any]]) ?? []).compactMap { $0["id"] as? String }
        return ids.isEmpty ? .failed("The service listed no models.") : .ok(models: ids)
    }
}

/// The E2B credit gauge. E2B has no API for the balance, so Rocket estimates it: it notes which of your
/// computers are running each time it looks (GET /v2/sandboxes) and prices those seconds at E2B's rates.
public struct E2BCreditLedger: Codable, Equatable, Sendable {
    /// E2B's per-second prices (e2b.dev/pricing, Hobby and Pro): per vCPU and per GiB of memory.
    public static let perCPUSecond = 0.000014
    public static let perGiBSecond = 0.0000045
    public static let warnBelow = 20.0
    /// E2B pauses a computer after an hour of running, so one look never counts more than that.
    public static let maxGap: TimeInterval = 3600

    public var startingCredit: Double = 100
    public var usedUsd: Double = 0
    /// Sandbox id -> counted up to.
    public var countedUntil: [String: Date] = [:]
    public init() {}

    public struct Running: Equatable, Sendable {
        public var id: String; public var startedAt: Date; public var cpus: Int; public var memoryMB: Int
        public init(id: String, startedAt: Date, cpus: Int, memoryMB: Int) { self.id = id; self.startedAt = startedAt; self.cpus = cpus; self.memoryMB = memoryMB }
        public var perSecond: Double { Double(cpus) * E2BCreditLedger.perCPUSecond + Double(memoryMB) / 1024 * E2BCreditLedger.perGiBSecond }
    }

    public mutating func record(_ running: [Running], now: Date) {
        for r in running {
            let from = max(countedUntil[r.id] ?? r.startedAt, r.startedAt, now.addingTimeInterval(-Self.maxGap))
            if now > from { usedUsd += now.timeIntervalSince(from) * r.perSecond }
            countedUntil[r.id] = now
        }
        // Forget computers not seen for a day.
        countedUntil = countedUntil.filter { now.timeIntervalSince($0.value) < 86_400 }
    }

    public var leftUsd: Double { max(0, startingCredit - usedUsd) }
    public var warning: String? {
        leftUsd < Self.warnBelow ? String(format: "About $%.0f of E2B credit left. Add a card or more credit in E2B before it runs out.", leftUsd) : nil
    }

    public static func parseRunning(_ data: Data) -> [Running] {
        let arr = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] ?? []
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let g = ISO8601DateFormatter()
        return arr.compactMap { o in
            guard let id = o["sandboxID"] as? String, let s = o["startedAt"] as? String,
                  let at = f.date(from: s) ?? g.date(from: s), (o["state"] as? String ?? "running") == "running" else { return nil }
            return Running(id: id, startedAt: at, cpus: o["cpuCount"] as? Int ?? 1, memoryMB: o["memoryMB"] as? Int ?? 1024)
        }
    }
}

/// Once a day Rocket compares its own spending record with the drop in the OneProvider balance.
public struct SpendCheck: Codable, Equatable, Sendable {
    public var at: Date
    public var balance: Double
    public var recorded: Double

    public init(at: Date, balance: Double, recorded: Double) { self.at = at; self.balance = balance; self.recorded = recorded }

    public func isDue(now: Date) -> Bool { now.timeIntervalSince(at) >= 20 * 3600 }

    /// The gap worth showing: OneProvider's balance fell by more than Rocket recorded (or less), by over $1 and 10%.
    public func gap(balanceNow: Double, recordedNow: Double) -> String? {
        // A top-up or a new month (the record starts again): nothing to compare this time.
        guard balanceNow <= balance, recordedNow >= recorded else { return nil }
        let dropped = balance - balanceNow
        let ours = recordedNow - recorded
        let diff = dropped - ours
        guard abs(diff) > max(1, 0.1 * max(dropped, ours)) else { return nil }
        return diff > 0
            ? String(format: "Your OneProvider balance dropped $%.2f since yesterday but Rocket recorded $%.2f. Something else may be using the key.", dropped, ours)
            : String(format: "Rocket recorded $%.2f since yesterday but your OneProvider balance dropped only $%.2f.", ours, max(0, dropped))
    }
}

/// What a card picture costs before the Roadmap is drawn (plan: picture cost estimate).
public enum PictureCost {
    /// A 1024×1024 medium picture: a short prompt in, about 1,056 picture tokens out.
    public static let promptTokens = 300.0
    public static let pictureTokens = 1056.0
    public static let fallbackUsd = 0.02

    public static func each(input: Double?, output: Double?) -> Double {
        guard let i = input, let o = output, i > 0 || o > 0 else { return fallbackUsd }
        return (promptTokens * i + pictureTokens * o) / 1_000_000
    }

    public static func line(input: Double?, output: Double?) -> String {
        let c = each(input: input, output: output)
        let amount = c < 0.10 ? String(format: "%.0f¢", (c * 100).rounded(.up)) : String(format: "$%.2f", c)
        return "Each screen card gets a picture, about \(amount) each."
    }
}
