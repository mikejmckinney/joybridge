import Foundation

/// Merges the reports of approved Joy-Cons into one gamepad. Reports from any
/// other Joy-Con go no further than this.
public struct InputGate {
    /// Reports come many times a second, so after this long they have stopped.
    static let silenceLimit: TimeInterval = 0.5

    public private(set) var approved: Set<UUID>
    private var state = GamepadState()
    private var lastReport: [Side: TimeInterval] = [:]

    public init(approved: Set<UUID> = []) {
        self.approved = approved
    }

    public mutating func approve(_ joyCon: UUID) {
        approved.insert(joyCon)
    }

    public mutating func forgetAll() {
        approved = []
    }

    /// The gamepad after this report, or nil if the Joy-Con isn't approved.
    public mutating func receive(
        _ input: JoyConInput, from joyCon: UUID, side: Side, now: TimeInterval
    ) -> GamepadState? {
        guard approved.contains(joyCon) else { return nil }
        lastReport[side] = now
        state.apply(input, from: side)
        return state
    }

    public mutating func disconnect(_ side: Side) -> GamepadState {
        lastReport[side] = nil
        state.clear(side)
        return state
    }

    /// Lets go of whatever a Joy-Con held when its reports stopped. Nil when
    /// nothing changed.
    public mutating func releaseSilent(now: TimeInterval) -> GamepadState? {
        let silent = lastReport.filter { now - $0.value >= Self.silenceLimit }.keys
        guard !silent.isEmpty else { return nil }
        for side in silent {
            lastReport[side] = nil
            state.clear(side)
        }
        return state
    }
}
