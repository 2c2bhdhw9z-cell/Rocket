import Foundation

/// Per-million-token prices from the provider's model list (rule 7, 55).
public struct ModelPrice: Codable, Equatable, Sendable {
    public var input: Double
    public var output: Double
    public var cacheWrite: Double?
    public var cacheRead: Double?

    public init(input: Double, output: Double, cacheWrite: Double? = nil, cacheRead: Double? = nil) {
        self.input = input; self.output = output; self.cacheWrite = cacheWrite; self.cacheRead = cacheRead
    }

    /// True when cache rates are missing, so the cost is shown as "approximate".
    public var isApproximate: Bool { cacheWrite == nil || cacheRead == nil }
}

public struct TokenUsage: Codable, Equatable, Sendable {
    public var input: Int
    public var output: Int
    public var cacheWrite: Int
    public var cacheRead: Int
    public init(input: Int = 0, output: Int = 0, cacheWrite: Int = 0, cacheRead: Int = 0) {
        self.input = input; self.output = output; self.cacheWrite = cacheWrite; self.cacheRead = cacheRead
    }
}

public enum Spending {
    public static func cost(_ u: TokenUsage, _ p: ModelPrice) -> Double {
        let m = 1_000_000.0
        let cw = p.cacheWrite ?? p.input
        let cr = p.cacheRead ?? p.input
        return Double(u.input) * p.input / m + Double(u.output) * p.output / m
            + Double(u.cacheWrite) * cw / m + Double(u.cacheRead) * cr / m
    }

    /// Reserve before a call: the whole prompt at the cache-write rate plus max_tokens of output (rule 55).
    public static func reservation(promptTokens: Int, maxTokens: Int, _ p: ModelPrice) -> Double {
        let m = 1_000_000.0
        let rate = max(p.cacheWrite ?? p.input, p.input)
        return Double(promptTokens) * rate / m + Double(maxTokens) * p.output / m
    }

    /// The month a moment belongs to, in the owner's pinned time zone: "2026-11".
    public static func monthKey(_ date: Date, timeZone: String) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: timeZone) ?? .current
        let c = cal.dateComponents([.year, .month], from: date)
        return String(format: "%04d-%02d", c.year ?? 0, c.month ?? 0)
    }
}
