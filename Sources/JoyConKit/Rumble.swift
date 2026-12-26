import Foundation

/// How hard a game wants the controller to shake, from 0 to 1. `low` is the
/// heavy motor of an Xbox controller and `high` the light one.
public struct Rumble: Equatable, Sendable {
    public let low, high: Float

    public static let off = Rumble(low: 0, high: 0)
    /// Both motors at full strength, for the Test Rumble command.
    public static let full = Rumble(low: 1, high: 1)

    public func scaled(by strength: Float) -> Rumble {
        Rumble(low: low * strength, high: high * strength)
    }

    /// The frequency codes SDL settled on for Switch 2 controllers.
    private static let lowFrequency: UInt64 = 0x112
    private static let highFrequency: UInt64 = 0x187
    /// The field goes up to 1023. SDL stops here because stronger vibration
    /// might damage the motor.
    private static let maxAmplitude: Float = 453

    /// The vibration packet a Joy-Con expects. `counter` goes up by one with
    /// each packet and wraps after 15.
    func packet(counter: UInt8) -> [UInt8] {
        Self.packet(
            counter: counter,
            first: (Self.highFrequency, Self.amplitude(high)),
            second: (Self.lowFrequency, Self.amplitude(low))
        )
    }

    /// Two tones, each a 10-bit frequency code and a 10-bit amplitude.
    static func packet(
        counter: UInt8,
        first: (frequency: UInt64, amplitude: UInt64),
        second: (frequency: UInt64, amplitude: UInt64)
    ) -> [UInt8] {
        let tones = first.frequency | first.amplitude << 10 | second.frequency << 20 | second.amplitude << 30
        let sample = (0..<5).map { UInt8(truncatingIfNeeded: tones >> ($0 * 8)) }
        return [0x00, 0x50 | counter & 0x0F] + sample + [UInt8](repeating: 0, count: 35)
    }

    private static func amplitude(_ strength: Float) -> UInt64 {
        UInt64(max(0, min(1, strength)) * maxAmplitude)
    }
}

/// Decides which vibration packet to send next. A packet lasts only a moment,
/// so the owner asks for one every `interval` until this returns nil.
public struct RumblePlayer {
    public static let interval: TimeInterval = 0.015

    private var rumble = Rumble.off
    /// True until the Joy-Cons have been told to stop.
    private var isShaking = false
    private var endsAt: TimeInterval = 0
    private var counter: UInt8 = 0

    public init() {}

    public mutating func play(_ rumble: Rumble, for duration: TimeInterval, now: TimeInterval) {
        self.rumble = rumble
        endsAt = now + duration
        if rumble != .off { isShaking = true }
    }

    /// Ends with one silent packet, then nil.
    public mutating func nextPacket(now: TimeInterval) -> [UInt8]? {
        guard isShaking else { return nil }
        if now >= endsAt { rumble = .off }
        isShaking = rumble != .off
        defer { counter = (counter + 1) & 0x0F }
        return rumble.packet(counter: counter)
    }
}
