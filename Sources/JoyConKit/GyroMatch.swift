import Foundation

/// Measures how a game answers the right stick, so that `GyroStick` can turn
/// the view as far as the Joy-Con turns. The player watches the game and
/// presses A at the right moments:
///
/// 1. A starts it. The stick then tilts slowly to the right.
/// 2. A when the view starts to move.
/// 3. A each time the same object passes the middle, while the view spins.
public struct GyroMatch {
    public enum Progress: Equatable, Sendable {
        case running
        /// A press was taken.
        case step
        /// The settings to use for this game, named as in the key map.
        case done(gyroStickStart: Float, gyroStickFullTurn: Float)
        case stopped
    }

    private enum Phase {
        case waiting
        case creeping(since: TimeInterval)
        case spinning(start: Float, since: TimeInterval, passes: [TimeInterval])
    }

    /// Slow, so that a late press changes little.
    private static let tiltPerSecond: Float = 0.04
    /// A usual delay between the view moving and the press, with some
    /// streaming. It doesn't matter for the spin, where every press is late by
    /// the same time.
    private static let pressDelay: TimeInterval = 0.4
    private static let largestStart: Float = 0.6
    private static let turns = 3
    private static let longestSpin: TimeInterval = 60

    /// Still reaches the game, because many games turn at another speed while
    /// aiming.
    private let gyroButton: Buttons
    private var phase = Phase.waiting
    private var isPressed = true

    public init(_ map: KeyMap) throws {
        gyroButton = try map.gyroHold()
    }

    /// - Returns: what the game should see, and how far the measurement is.
    public mutating func update(_ state: GamepadState, now: TimeInterval) -> (report: Data, progress: Progress) {
        let press = state.buttons.contains(.a) && !isPressed
        isPressed = state.buttons.contains(.a)
        // Without the right Joy-Con nobody could stop the view from spinning.
        guard state.input(.right) != nil, !state.buttons.contains(.b) else {
            return (XboxReport.encode(GamepadState()), .stopped)
        }
        let progress = advance(press: press, now: now)

        let tilt: Float
        switch phase {
        case .waiting:
            // The player can still walk and look around.
            return (XboxReport.encode(state.keeping(Buttons(rawValue: ~0).subtracting(.a))), progress)
        case .creeping(let since): tilt = Float(now - since) * Self.tiltPerSecond
        case .spinning: tilt = 1
        }
        return (XboxReport.encode(state.keeping(gyroButton), rightStick: SIMD2(tilt, 0)), progress)
    }

    private mutating func advance(press: Bool, now: TimeInterval) -> Progress {
        switch phase {
        case .waiting:
            guard press else { return .running }
            phase = .creeping(since: now)
        case .creeping(let since):
            let tilt = Float(now - since) * Self.tiltPerSecond
            guard tilt < Self.largestStart else { return .stopped }
            guard press else { return .running }
            let start = Float(now - since - Self.pressDelay) * Self.tiltPerSecond
            phase = .spinning(start: max(0, start), since: now, passes: [])
        case .spinning(let start, let since, let passes):
            guard now - since <= Self.longestSpin else { return .stopped }
            guard press else { return .running }
            let passes = passes + [now]
            phase = .spinning(start: start, since: since, passes: passes)
            if passes.count > Self.turns {
                return .done(
                    gyroStickStart: (start * 100).rounded() / 100,
                    gyroStickFullTurn: (360 * Float(Self.turns) / Float(now - passes[0])).rounded()
                )
            }
        }
        return .step
    }
}
