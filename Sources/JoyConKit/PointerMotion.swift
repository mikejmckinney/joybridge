import Foundation

/// How far to move the pointer and scroll the page, in whole points. The
/// pointer's y points down like the screen. Scrolling up is positive.
public struct PointerStep: Equatable, Sendable {
    public let move, scroll: SIMD2<Float>
}

/// Adds up the movement asked for by the sticks, the mouse sensors and the gyro.
struct PointerMotion {
    private static let stickDeadZone: Float = 0.12
    /// A Joy-Con reports about every 30 ms. Its sensor movement is handed out
    /// over that time, so the pointer glides instead of jumping.
    private static let sensorSpread: Float = 0.03
    /// The last turning speed stands in for a late report this long at most.
    private static let gyroLifetime: Float = 0.1
    /// Slower turns than this, in degrees per second, are damped. A hand is
    /// never perfectly still.
    private static let gyroSteadyBelow: Float = 3

    private let map: KeyMap
    private var stickVelocity = SIMD2<Float>.zero
    private var scrollVelocity = SIMD2<Float>.zero
    private var gyroVelocity = SIMD2<Float>.zero
    private var gyroTimeLeft: Float = 0
    /// Sensor movement not handed out yet.
    private var arriving = SIMD2<Float>.zero
    /// Fractions of a point left over from earlier steps.
    private var owedMove = SIMD2<Float>.zero
    private var owedScroll = SIMD2<Float>.zero
    private var lastSample: [Side: MouseSample] = [:]
    /// Which way is up for the right Joy-Con, averaged over recent reports.
    private var up: SIMD3<Float>?
    private var lastRight: JoyConInput?

    init(_ map: KeyMap) {
        self.map = map
    }

    var isActive: Bool {
        stickVelocity != .zero || scrollVelocity != .zero || length(arriving) > 0.5
            || (gyroVelocity != .zero && gyroTimeLeft > 0)
    }

    /// - Parameters:
    ///   - surfaces: the Joy-Cons being used as a mouse.
    ///   - isAiming: whether the gyro moves the pointer right now.
    mutating func update(_ state: GamepadState, surfaces: Set<Side>, isAiming: Bool) {
        stickVelocity = .zero
        scrollVelocity = .zero
        for side in Side.allCases {
            let stick = state.stick(side)
            if surfaces.contains(side) {
                scrollVelocity += curve(stick) * map.scrollSpeed
            } else if map.stick(side).mouse == true {
                stickVelocity += SIMD2(1, -1) * curve(stick) * map.mouseSpeed
            }
            followSensor(state.input(side)?.mouse, side: side, isOnSurface: surfaces.contains(side))
        }
        followGyro(state.input(.right), isAiming: isAiming)
    }

    mutating func advance(by seconds: Float) -> PointerStep {
        let arrived = arriving * min(1, seconds / Self.sensorSpread)
        arriving -= arrived
        let gyroSeconds = min(seconds, gyroTimeLeft)
        gyroTimeLeft -= gyroSeconds
        owedMove += stickVelocity * seconds + gyroVelocity * gyroSeconds + arrived
        owedScroll += scrollVelocity * seconds
        return PointerStep(move: takeWhole(&owedMove), scroll: takeWhole(&owedScroll))
    }

    /// The sensor counts up and down from an arbitrary start and wraps, so only
    /// the change since the last report means anything.
    private mutating func followSensor(_ sample: MouseSample?, side: Side, isOnSurface: Bool) {
        guard let sample, isOnSurface else {
            lastSample[side] = nil
            return
        }
        if let last = lastSample[side] {
            let change = SIMD2(
                Float(Int16(bitPattern: sample.x &- last.x)),
                Float(Int16(bitPattern: sample.y &- last.y))
            )
            arriving += change * map.sensorSpeed
        }
        lastSample[side] = sample
    }

    private mutating func followGyro(_ right: JoyConInput?, isAiming: Bool) {
        guard let right else {
            up = nil
            lastRight = nil
            gyroVelocity = .zero
            return
        }
        if right != lastRight {
            lastRight = right
            up = up.map { $0 + (right.acceleration - $0) * 0.1 } ?? right.acceleration
            gyroTimeLeft = Self.gyroLifetime
        }
        guard isAiming else {
            gyroVelocity = .zero
            return
        }
        let turn = SIMD2(yaw(of: right.rotation), -right.rotation.x)
        let speed = length(turn)
        gyroVelocity = turn * min(1, speed / Self.gyroSteadyBelow) * map.gyroSpeed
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

    /// Squared, so small tilts aim precisely.
    private func curve(_ stick: SIMD2<Float>) -> SIMD2<Float> {
        let tilt = length(stick)
        guard tilt > Self.stickDeadZone else { return .zero }
        let amount = min(1, (tilt - Self.stickDeadZone) / (1 - Self.stickDeadZone))
        return stick / tilt * amount * amount
    }

    private func takeWhole(_ owed: inout SIMD2<Float>) -> SIMD2<Float> {
        let whole = owed.rounded(.towardZero)
        owed -= whole
        return whole
    }
}

private func length<Vector: SIMD>(_ vector: Vector) -> Float where Vector.Scalar == Float {
    (vector * vector).sum().squareRoot()
}

/// Counts clicks the way macOS does, because it doesn't do so for clicks an
/// app makes. Without this a double-click is only two single ones.
public struct ClickCounter {
    /// How far the pointer may wander between the clicks, in points.
    private static let reach: Float = 5

    private var last: (button: MouseButton, position: SIMD2<Float>, time: TimeInterval, count: Int)?

    public init() {}

    /// 1 for a single click, 2 for the second of a double-click, and so on.
    public mutating func press(
        _ button: MouseButton, at position: SIMD2<Float>, time: TimeInterval, interval: TimeInterval
    ) -> Int {
        var count = 1
        if let last, last.button == button, time - last.time <= interval,
           length(position - last.position) <= Self.reach {
            count = last.count + 1
        }
        last = (button, position, time, count)
        return count
    }
}
