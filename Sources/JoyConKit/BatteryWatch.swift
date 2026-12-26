import Foundation

/// Decides when a low battery is worth telling the user about.
public struct BatteryWatch {
    private static let low = 20
    /// Charged again, so the next time it runs low is news.
    private static let charged = 40

    /// The lowest percentage already told, by Joy-Con.
    private var told: [UUID: Int] = [:]

    public init() {}

    /// - Returns: the percentage to tell, or nil when there is nothing new. A
    ///   guess on another controller's scale never counts.
    /// - Parameter canTell: without it nothing counts as told.
    public mutating func warning(for joyCon: UUID, _ battery: Battery, canTell: Bool) -> Int? {
        guard battery.source != .guess else { return nil }
        let percent = battery.percent
        if percent >= Self.charged { told[joyCon] = nil }
        guard canTell, percent <= Self.low, percent < told[joyCon] ?? .max else { return nil }
        told[joyCon] = percent
        return percent
    }
}
