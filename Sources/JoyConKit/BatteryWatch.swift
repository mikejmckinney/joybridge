import Foundation

/// Decides when a low battery is worth telling the user about.
public struct BatteryWatch {
    private static let low = 20
    /// Charged again, so the next time it runs low is news.
    private static let charged = 40
    /// A Joy-Con with more than this isn't low, whatever its gauge seems to say.
    /// A recorded one was half full at 3.42 V.
    private static let healthyVolts = 3.6

    /// The lowest percentage already told, by Joy-Con.
    private var told: [UUID: Int] = [:]

    public init() {}

    /// - Returns: the percentage to tell, or nil when there is nothing new. A
    ///   guess from the voltage alone never counts.
    public mutating func warning(for joyCon: UUID, _ battery: Battery) -> Int? {
        guard !battery.isEstimate, let percent = battery.percent else { return nil }
        if percent >= Self.charged { told[joyCon] = nil }
        guard percent <= Self.low, battery.volts < Self.healthyVolts, percent < told[joyCon] ?? .max else { return nil }
        told[joyCon] = percent
        return percent
    }
}
