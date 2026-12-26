extension KeyMap {
    public func deadZone(_ side: Side) -> Float {
        side == .left ? leftDeadZone : rightDeadZone
    }

    /// What the outputs get: the same state with both dead zones taken out. A
    /// stick starts from zero at the edge of its zone, so it doesn't jump there.
    public func withoutDeadZones(_ state: GamepadState) -> GamepadState {
        var state = state
        for side in Side.allCases {
            let zone = deadZone(side)
            guard zone > 0, var input = state.input(side) else { continue }
            let tilt = length(input.stick)
            input.stick = tilt > zone ? input.stick / tilt * (tilt - zone) / (1 - zone) : .zero
            state.apply(input, from: side)
        }
        return state
    }
}
