import Foundation

/// How full a Joy-Con's battery is, in the ten steps a Switch 2 uses.
public struct Battery: Equatable, Sendable {
    public enum Source: Sendable {
        /// The Joy-Con's own gauge.
        case gauge
        /// The gauge when it was read, and the voltage since.
        case tracked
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

    /// Shows the voltage too when the level isn't the one the gauge gave.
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
              millivolts.allSatisfy((2000..<Self.full).contains), millivolts.first != millivolts.last else { return nil }
    }

    /// Where charging ends, for a place within the highest level.
    private static let full = 4200

    /// - Returns: the level and how far it is to the next, from 0 to below 10.
    func position(at volts: Double) -> Double {
        let steps = millivolts.reversed().map(Double.init) + [Double(Self.full)]
        let now = min(volts * 1000, steps[steps.count - 1] - 1)
        guard let level = steps.lastIndex(where: { $0 <= now }) else { return 0 }
        return Double(level) + (now - steps[level]) / (steps[level + 1] - steps[level])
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
    /// The place on the scale where the gauge was read, and the place its reading
    /// stands for. Between it and either end the scale is stretched to fit, so
    /// empty stays empty and full stays full.
    private var anchor: (scale: Double, gauge: Double)?
    private var volts = 0.0
    private var count = 0.0
    private var level = 0

    mutating func add(volts new: Double) {
        guard new > 0 else { return }
        count += 1
        volts += (new - volts) / min(count, Self.memory)
        if let gauge, anchor == nil {
            // The gauge stands until there is enough to compare it with.
            guard count >= Self.comparable else { return }
            let position = position(at: volts)
            anchor = (position, Int(position) == gauge ? position : Double(gauge) + 0.5)
        }
        level = min(max(level, level(at: volts - Self.margin)), level(at: volts + Self.margin))
    }

    private func position(at volts: Double) -> Double { (scale ?? .published).position(at: volts) }

    private func level(at volts: Double) -> Int {
        let position = position(at: volts)
        guard let anchor, anchor.scale > 0 else { return Int(position) }
        if position <= anchor.scale { return Int(position * anchor.gauge / anchor.scale) }
        return Int(anchor.gauge + (position - anchor.scale) * (10 - anchor.gauge) / (10 - anchor.scale))
    }

    /// Reads the gauge from input report 0x07 or 0x08.
    /// - Returns: whether it was there. All zeros means the Joy-Con hasn't
    ///   filled the report in.
    mutating func add(status report: Data) -> Bool {
        guard report.count >= 2, report.contains(where: { $0 != 0 }) else { return false }
        let reading = Int([UInt8](report)[1] >> 2 & 0x0F)
        guard reading <= 9 else { return false }
        gauge = reading
        level = reading
        anchor = nil
        return true
    }

    /// Nil until the gauge or enough of the voltage is there.
    var battery: Battery? {
        guard gauge != nil || count >= Self.settled else { return nil }
        let source: Battery.Source = if let gauge {
            gauge == level ? .gauge : .tracked
        } else {
            scale != nil ? .scale : .guess
        }
        return Battery(level: level, volts: (volts * 100).rounded() / 100, source: source)
    }

    /// For the log, to see how well the two agree. Nil until both had their
    /// chance.
    var comparison: String? {
        guard count >= Self.comparable else { return nil }
        return "\(gauge.map { "gauge \($0) of 9" } ?? "no gauge"), \(String(format: "%.3f", volts)) V, which is "
            + "level \(Int(position(at: volts))) on \(scale == nil ? "the published" : "its own") scale"
    }
}
