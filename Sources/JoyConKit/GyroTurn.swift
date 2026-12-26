import Foundation

/// Follows how fast the right Joy-Con turns.
struct GyroTurn {
    /// Between these speeds, in degrees per second, more and more of a turn skips
    /// the smoothing. A quick turn isn't a tremor, and lag would show the most
    /// in one.
    private static let smoothedBelow: Float = 30
    private static let directFrom: Float = 60

    /// Which way is up for the Joy-Con, averaged over recent reports.
    private var up: SIMD3<Float>?
    private var last: JoyConInput?
    /// Degrees per second. Turning right and tilting up are positive.
    private(set) var speed = SIMD2<Float>.zero
    /// The smoothed part of it. Quick turns stay out of here, or they would go
    /// on after the hand has stopped.
    private var smoothed = SIMD2<Float>.zero

    /// Returns whether this is a new report. The state also changes when only
    /// the left Joy-Con reports.
    /// - Parameter smoothing: as in the key map.
    mutating func update(_ right: JoyConInput?, smoothing: Float) -> Bool {
        guard right != last else { return false }
        last = right
        guard let right else {
            up = nil
            speed = .zero
            smoothed = .zero
            return false
        }
        up = up.map { $0 + (right.acceleration - $0) * 0.1 } ?? right.acceleration
        let now = SIMD2(yaw(of: right.rotation), right.rotation.x)
        let quickness = (length(now) - Self.smoothedBelow) / (Self.directFrom - Self.smoothedBelow)
        let direct = now * max(0, min(1, quickness))
        smoothed = (now - direct) * (1 - smoothing) + smoothed * smoothing
        speed = direct + smoothed
        return true
    }

    /// Turning right is positive, however the Joy-Con is tilted. This is the
    /// "player space" method from http://gyrowiki.jibbsmart.com.
    private func yaw(of rotation: SIMD3<Float>) -> Float {
        guard let up, length(up) > 0 else { return -rotation.z }
        let level = up / length(up)
        let turn = -(rotation.y * level.y + rotation.z * level.z)
        let limit = (rotation.y * rotation.y + rotation.z * rotation.z).squareRoot()
        return min(abs(turn) * 1.41, limit) * (turn < 0 ? -1 : 1)
    }
}

/// Turns a game's view as far as the Joy-Con turns, using the right stick.
///
/// A stick sets how fast the view turns, not how far. So this keeps count of
/// the degrees the view still owes, and tilts the stick until they are paid.
public struct GyroStick {
    /// Seconds over which a turn is paid. A little longer than the 30 ms
    /// between reports, so the view doesn't stop and start.
    private static let spread: Float = 0.045
    /// A turn counts for no longer than this when reports stop coming.
    private static let longestGap: TimeInterval = 0.1
    /// Slower turns, in degrees per second, are a hand that isn't quite still.
    private static let steadyBelow: Float = 1.5
    /// Less than this many degrees isn't worth moving the stick for.
    private static let smallestDebt: Float = 0.05

    private let button: Buttons
    private let sensitivity: SIMD2<Float>
    private let smoothing: Float
    private let start: Float
    private let fullTurn: Float
    private var turn = GyroTurn()
    private var reportedAt: TimeInterval?
    private var owed = SIMD2<Float>.zero
    /// Degrees per second the stick asks for between these times.
    private var pace = SIMD2<Float>.zero
    private var pacedAt: TimeInterval = 0
    /// When the stick has to be worked out again, or nil while it rests.
    public private(set) var movesUntil: TimeInterval?

    public init(_ map: KeyMap) throws {
        button = try map.gyroHold()
        sensitivity = SIMD2(1, map.invertGyro ? -1 : 1) * map.gyroStickSpeed
        smoothing = map.gyroSmoothing
        start = min(max(map.gyroStickStart, 0), 0.9)
        fullTurn = max(map.gyroStickFullTurn, 1)
    }

    /// The right stick with the turn added while the gyro button is held.
    public mutating func rightStick(_ state: GamepadState, now: TimeInterval) -> SIMD2<Float> {
        let isNewReport = turn.update(state.input(.right), smoothing: smoothing)
        let gap = min(now - (reportedAt ?? now), Self.longestGap)
        if isNewReport { reportedAt = now }
        // The gyro button can be on the left Joy-Con, and still held when the
        // right one is gone.
        guard state.buttons.contains(button), state.input(.right) != nil else {
            owed = .zero
            rest()
            return state.rightStick
        }

        if let movesUntil {
            owed -= pace * Float(min(now, movesUntil) - pacedAt)
            pacedAt = min(now, movesUntil)
            if now >= movesUntil { rest() }
        }
        if isNewReport, length(turn.speed) > Self.steadyBelow {
            owed += turn.speed * sensitivity * Float(gap)
        }
        // A new pace only with a new report. Changing it for the left Joy-Con's
        // reports too would make the view pulse.
        if isNewReport || movesUntil == nil { setPace(now: now) }
        return tilt(from: state.rightStick)
    }

    private mutating func rest() {
        pace = .zero
        movesUntil = nil
    }

    private mutating func setPace(now: TimeInterval) {
        let debt = length(owed)
        guard debt >= Self.smallestDebt else { return rest() }
        // A turn faster than the game allows is paid off afterwards.
        let speed = min(debt / Self.spread, fullTurn)
        pace = owed / debt * speed
        pacedAt = now
        movesUntil = now + TimeInterval(debt / speed)
    }

    /// Games ignore a small tilt, so the turn is added to the part of the
    /// thumb's tilt that they notice.
    private func tilt(from thumb: SIMD2<Float>) -> SIMD2<Float> {
        guard pace != .zero else { return thumb }
        let amount = length(thumb)
        let noticed = amount > start ? thumb / amount * (amount - start) / (1 - start) : .zero
        let wanted = noticed + pace / fullTurn
        guard length(wanted) > 0 else { return .zero }
        return wanted / length(wanted) * min(1, start + (1 - start) * length(wanted))
    }
}

func length<Vector: SIMD>(_ vector: Vector) -> Float where Vector.Scalar == Float {
    (vector * vector).sum().squareRoot()
}
