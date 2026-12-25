import Foundation

/// What a Joy-Con says about its battery.
public struct Battery: Equatable, Sendable {
    /// From the Joy-Con's own gauge, 0 to 9.
    public private(set) var level: Int?
    public private(set) var volts: Double = 0

    public init() {}

    public mutating func update(volts: Double) {
        self.volts = (volts * 100).rounded() / 100
    }

    /// Reads the gauge from input report 0x07 or 0x08.
    public mutating func update(status report: Data) {
        // All zeros means the Joy-Con hasn't filled the report in.
        guard report.count >= 2, report.contains(where: { $0 != 0 }) else { return }
        let reading = Int([UInt8](report)[1] >> 2 & 0x0F)
        if reading <= 9 { level = reading }
    }

    /// The voltage stands in until the gauge has been read.
    public var summary: String? {
        if let level { return "about \((level + 1) * 10)%" }
        return volts > 0 ? String(format: "%.2f V", volts) : nil
    }
}
