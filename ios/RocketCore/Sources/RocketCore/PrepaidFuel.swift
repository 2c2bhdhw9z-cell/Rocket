import Foundation

/// Fuel is the owner's real OneProvider prepaid balance (GET /v1/dashboard/balance: `balance_usd`). It only goes up when
/// the owner tops it up, so there is no monthly reset. A fill bar needs to know how full "full" is: the balance right after
/// the last top-up. Rocket notices a top-up when the balance it reads is higher than the one it read before. Until it has
/// seen one, there is no bar, only the balance.
public struct PrepaidFuel: Codable, Equatable, Sendable {
    public var lastSeen: Double?
    public var afterTopUp: Double?

    public init(lastSeen: Double? = nil, afterTopUp: Double? = nil) { self.lastSeen = lastSeen; self.afterTopUp = afterTopUp }

    /// A new balance reading (in USD).
    public mutating func saw(_ balance: Double) {
        if let last = lastSeen, balance > last + 0.005 { afterTopUp = balance }
        lastSeen = balance
    }

    /// How full the bar is (balance over the balance after the last top-up), or nil when no top-up has been seen.
    public var fraction: Double? {
        guard let full = afterTopUp, full > 0, let now = lastSeen else { return nil }
        return min(1, max(0, now / full))
    }

    /// "$49.19", or "$49.19 of $100.00" when the last top-up's level is known; nil when the balance isn't known yet.
    public var label: String? {
        guard let now = lastSeen else { return nil }
        if fraction != nil, let full = afterTopUp { return String(format: "$%.2f of $%.2f", now, full) }
        return String(format: "$%.2f", now)
    }
}
