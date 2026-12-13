import Foundation

/// Rule 46: when to sum up a long chat.
public enum Compaction {
    public static let defaultContext = 128_000
    public static let minimumContextToBuild = 64_000

    /// min(context - reply budget - 10%, 80% of context, ceiling): the same line as the phone's auto-compact (80%).
    public static func point(context: Int?, replyBudget: Int, ceiling: Int = Int.max) -> Int {
        let ctx = context ?? defaultContext
        let a = Int(Double(ctx - replyBudget) * 0.9)
        let b = ctx * 4 / 5
        return max(0, min(a, b, ceiling))
    }

    public static func canBuild(context: Int?) -> Bool { (context ?? defaultContext) >= minimumContextToBuild }

    /// Protected items (rules, notes, Remember, milestone, skill list) may use at most 35% of the point.
    public static func protectedBudget(point: Int) -> Int { Int(Double(point) * 0.35) }

    /// 0...1 fill for the context meter.
    public static func meterFill(used: Int, point: Int) -> Double {
        guard point > 0 else { return 1 }
        return min(1, max(0, Double(used) / Double(point)))
    }

    /// A rough token estimate for text we haven't sent yet (about 4 characters per token).
    public static func estimateTokens(_ text: String) -> Int { max(1, (text.utf8.count + 3) / 4) }
}
