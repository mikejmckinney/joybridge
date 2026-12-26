import Foundation

/// Tells when nobody has used the Joy-Cons for a while. They count together, so
/// using one keeps the other on.
public struct IdleWatch {
    /// How far a stick has to move outside its dead zone.
    private static let stickMove: Float = 0.1
    /// Counts of the mouse sensor, more than it jitters on a table.
    private static let mouseMove = 100
    /// Degrees per second while aiming by gyro, more than one at rest reads.
    private static let turning: Float = 10

    /// Each Joy-Con as it was when it was last used, not as it was a moment ago.
    /// Something that rests on a button or a stick counts only once that way.
    private var last: [Side: JoyConInput] = [:]
    private var usedAt: TimeInterval = 0

    public init() {}

    /// Call it with each report of a Joy-Con that may control the Mac.
    /// Connecting counts as use.
    public mutating func receive(
        _ state: GamepadState, from side: Side, map: KeyMap, isGyroOn: Bool, now: TimeInterval
    ) {
        let state = map.withoutDeadZones(state)
        guard let input = state.input(side) else { return }
        if let before = last[side], !Self.isAiming(state, side, map: map, isGyroOn: isGyroOn),
           !Self.isUsed(input, since: before, isOnSurface: state.surfaces(after: [side]).contains(side)) { return }
        last[side] = input
        usedAt = now
    }

    public mutating func forget(_ side: Side) {
        last[side] = nil
    }

    /// Whether the Joy-Cons went unused for this long. Then the time starts over.
    public mutating func runsOut(after limit: TimeInterval, now: TimeInterval) -> Bool {
        guard !last.isEmpty, now - usedAt >= limit else { return false }
        usedAt = now
        return true
    }

    private static func isUsed(_ input: JoyConInput, since before: JoyConInput, isOnSurface: Bool) -> Bool {
        if input.buttons != before.buttons || length(input.stick - before.stick) > stickMove { return true }
        guard isOnSurface, let mouse = input.mouse, let start = before.mouse else { return false }
        // The position wraps around.
        let x = Int(Int16(bitPattern: mouse.x &- start.x)), y = Int(Int16(bitPattern: mouse.y &- start.y))
        return max(abs(x), abs(y)) > mouseMove
    }

    /// Aiming by gyro can go on for long with one button held, or none.
    private static func isAiming(_ state: GamepadState, _ side: Side, map: KeyMap, isGyroOn: Bool) -> Bool {
        guard isGyroOn, side == .right, let right = state.input(.right), let hold = try? map.gyroHold()
        else { return false }
        return state.buttons.contains(hold) && length(right.rotation) > turning
    }
}

/// Joy-Cons that JoyBridge turned off. One may take that for a lost connection
/// and call this Mac at once, and answering would turn it on again.
public struct TurnedOff {
    /// Without a call for this long, it is off. The next one is a button press.
    private static let silence: TimeInterval = 5

    private var heardAt: [UUID: TimeInterval] = [:]

    public init() {}

    public mutating func add(_ joyCon: UUID, now: TimeInterval) {
        heardAt[joyCon] = now
    }

    /// Whether to answer a call from this Joy-Con.
    /// - Parameter isInSync: whether someone holds SYNC, which is always meant.
    public mutating func shouldAnswer(_ joyCon: UUID, isInSync: Bool, now: TimeInterval) -> Bool {
        if !isInSync, let last = heardAt[joyCon], now - last < Self.silence {
            heardAt[joyCon] = now
            return false
        }
        heardAt[joyCon] = nil
        return true
    }
}
