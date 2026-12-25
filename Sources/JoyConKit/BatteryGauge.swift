/// Estimates how full a Joy-Con's battery is. Its reports carry a voltage but
/// no percentage.
public struct BatteryGauge {
    /// Typical for a lithium cell that charges to 4.45 V. Its average voltage
    /// is close to the 3.89 V printed on the Joy-Con 2 battery. Nobody has
    /// recorded a full discharge of a real one.
    private static let curve: [(volts: Double, percent: Double)] = [
        (3.40, 0), (3.60, 5), (3.70, 12), (3.75, 22), (3.80, 37), (3.85, 50),
        (3.90, 58), (4.00, 68), (4.10, 77), (4.20, 85), (4.30, 92), (4.45, 100),
    ]

    private var volts: Double?

    public init() {}

    /// Averages over the last thousand reports or so, because rumble pulls the
    /// voltage down for as long as it plays. That is half a minute at 33 a second.
    public mutating func add(volts new: Double) {
        guard new > 0 else { return }
        volts = volts.map { $0 + (new - $0) * 0.001 } ?? new
    }

    /// To the nearest 5, or nil before the first report.
    public var percent: Int? {
        guard let volts else { return nil }
        guard let upper = Self.curve.firstIndex(where: { volts < $0.volts }) else { return 100 }
        guard upper > 0 else { return 0 }
        let (low, high) = (Self.curve[upper - 1], Self.curve[upper])
        let share = (volts - low.volts) / (high.volts - low.volts)
        return Int(((low.percent + share * (high.percent - low.percent)) / 5).rounded()) * 5
    }
}
