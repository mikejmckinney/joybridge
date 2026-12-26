import Foundation

/// How full a Joy-Con's battery is, in the ten steps a Switch 2 uses.
public struct Battery: Equatable, Sendable {
    public enum Source: Sendable {
        /// The Joy-Con's gauge, which is what the console shows.
        case gauge
        /// Its voltage on the scale stored in it.
        case scale
        /// Its voltage on the scale of another controller.
        case guess
    }

    /// From 0 to 9.
    public let level: Int
    /// Averaged. It sags whenever the Joy-Con shakes.
    public let volts: Double
    public let source: Source

    public var percent: Int { (level + 1) * 10 }

    /// Shows the voltage too when the Joy-Con hasn't given the level itself.
    public var summary: String {
        source == .gauge ? "\(percent)%" : "about \(percent)% (\(String(format: "%.2f", volts)) V)"
    }
}

/// The voltages at which a controller goes from one level to the next, highest
/// first. A Joy-Con that is nearly full reads about 3.7 V, where a phone would be
/// half empty, so the usual curve for lithium batteries is far off.
struct BatteryScale: Equatable {
    static let address: UInt32 = 0x1FB040

    /// From memory_layout.md in ndeadly's switch2_controller_research. Its
    /// meaning was worked out in https://github.com/seedds/nxnative/pull/2129.
    static let published = BatteryScale(
        millivolts: [3737, 3540, 3404, 3285, 3216, 3174, 3069, 3063, 2986, 2730]
    )

    let millivolts: [Int]

    private init(millivolts: [Int]) { self.millivolts = millivolts }

    /// Nil for a block that can't be a scale.
    init?(_ block: FlashBlock) {
        let numbers = block.data[0x0A..<0x1E]
        millivolts = stride(from: numbers.startIndex, to: numbers.endIndex, by: 2).map {
            Int(littleEndian(numbers[$0..<$0 + 2]))
        }
        guard zip(millivolts, millivolts.dropFirst()).allSatisfy({ $0 >= $1 }),
              millivolts.allSatisfy((2000...4500).contains), millivolts.first != millivolts.last else { return nil }
    }

    func level(at volts: Double) -> Int {
        let passed = millivolts.firstIndex { volts * 1000 >= Double($0) } ?? millivolts.count - 1
        return millivolts.count - 1 - passed
    }
}

/// Follows one battery. The gauge comes once, when the Joy-Con connects, because
/// a Joy-Con sends either the gauge or everything JoyBridge needs to play. The
/// voltage comes with every report and keeps the level up to date.
struct BatteryMeter {
    /// Reports that the average looks back on, about half a minute.
    private static let memory = 1000.0
    /// Enough reports, about a second, for the voltage to mean something.
    private static let settled = 30.0
    /// Enough, about ten seconds, to compare it with the gauge. The Joy-Con
    /// shakes when it connects, which lowers the first readings.
    private static let comparable = 300.0
    /// A level changes only this far past its edge, so it doesn't flicker there.
    private static let margin = 0.01

    var scale: BatteryScale?
    private(set) var gauge: Int?
    /// How far the gauge is from the scale.
    private var correction: Int?
    private var volts = 0.0
    private var count = 0.0
    private var level = 0

    mutating func add(volts new: Double) {
        guard new > 0 else { return }
        count += 1
        volts += (new - volts) / min(count, Self.memory)
        let scale = scale ?? .published
        level = min(max(level, scale.level(at: volts - Self.margin)), scale.level(at: volts + Self.margin))
        if let gauge, correction == nil, count >= Self.comparable { correction = gauge - level }
    }

    /// Reads the gauge from input report 0x07 or 0x08.
    /// - Returns: whether it was there. All zeros means the Joy-Con hasn't
    ///   filled the report in.
    mutating func add(status report: Data) -> Bool {
        guard report.count >= 2, report.contains(where: { $0 != 0 }) else { return false }
        let reading = Int([UInt8](report)[1] >> 2 & 0x0F)
        guard reading <= 9 else { return false }
        gauge = reading
        correction = nil
        return true
    }

    var hasVolts: Bool { count > 0 }

    /// Nil until the gauge or enough of the voltage is there.
    var battery: Battery? {
        guard gauge != nil || count >= Self.settled else { return nil }
        let shown = if let gauge { correction.map { min(max(level + $0, 0), 9) } ?? gauge } else { level }
        return Battery(
            level: shown, volts: (volts * 100).rounded() / 100,
            source: gauge != nil ? .gauge : scale != nil ? .scale : .guess
        )
    }

    /// For the log, to see how well the two agree. Nil until both had their
    /// chance.
    var comparison: String? {
        guard count >= Self.comparable else { return nil }
        return "\(gauge.map { "gauge \($0) of 9" } ?? "no gauge"), \(String(format: "%.3f", volts)) V, which is "
            + "level \(level) on \(scale == nil ? "the published" : "its own") scale"
    }
}
