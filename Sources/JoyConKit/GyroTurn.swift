import Foundation

/// Follows how fast the right Joy-Con turns.
struct GyroTurn {
    /// Which way is up for the Joy-Con, averaged over recent reports.
    private var up: SIMD3<Float>?
    private var last: JoyConInput?
    /// Degrees per second. Turning right and tilting up are positive.
    private(set) var speed = SIMD2<Float>.zero

    /// Returns whether this is a new report. The state also changes when only
    /// the left Joy-Con reports.
    mutating func update(_ right: JoyConInput?) -> Bool {
        guard right != last else { return false }
        last = right
        guard let right else {
            up = nil
            speed = .zero
            return false
        }
        up = up.map { $0 + (right.acceleration - $0) * 0.1 } ?? right.acceleration
        speed = SIMD2(yaw(of: right.rotation), right.rotation.x)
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

/// Lets the gyro push the right stick of the gamepad, for games that only
/// know sticks.
public struct GyroStick {
    /// Without a new report for this long, the stick lets go. Otherwise the
    /// view would keep turning while Bluetooth stalls.
    public static let lifetime: TimeInterval = 0.1
    /// Degrees per second that push the stick all the way at speed 1.
    private static let fullTurn: Float = 180
    /// Slower turns than this are a hand that isn't perfectly still.
    private static let steadyBelow: Float = 1.5

    private let button: Buttons
    private let gain: Float
    private let start: Float
    private var turn = GyroTurn()
    private var reportedAt: TimeInterval = 0

    public init(_ map: KeyMap) throws {
        button = try map.gyroHold()
        gain = map.gyroStickSpeed / Self.fullTurn
        start = min(max(map.gyroStickStart, 0), 0.9)
    }

    /// The right stick with the turn added while the gyro button is held.
    public mutating func rightStick(_ state: GamepadState, now: TimeInterval) -> SIMD2<Float> {
        if turn.update(state.input(.right)) { reportedAt = now }
        let stick = state.rightStick
        let speed = length(turn.speed)
        guard state.buttons.contains(button), speed > Self.steadyBelow, now - reportedAt < Self.lifetime
        else { return stick }

        // Games ignore a small tilt, so the turn is added to the part of the
        // tilt that they notice.
        let tilt = length(stick)
        let noticed = tilt > start ? stick / tilt * (tilt - start) / (1 - start) : .zero
        let wanted = noticed + turn.speed * gain
        let amount = length(wanted)
        guard amount > 0 else { return .zero }
        // Fades in, so a hand near the limit doesn't make the stick flicker.
        let fade = tilt > start ? 1 : min(1, speed / Self.steadyBelow - 1)
        return wanted / amount * min(1, start * fade + (1 - start) * amount)
    }
}

func length<Vector: SIMD>(_ vector: Vector) -> Float where Vector.Scalar == Float {
    (vector * vector).sum().squareRoot()
}
