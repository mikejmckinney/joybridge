extension GamepadState {
    /// Only what one Joy-Con does, held sideways with SL and SR on top. Its stick
    /// turns with it and becomes the left one. `GamepadMap.sideways` has the
    /// buttons.
    public func sideways(_ side: Side) -> GamepadState {
        var gamepad = GamepadState()
        guard var input = input(side) else { return gamepad }
        // Toward SL and SR is up now.
        input.stick = side == .left ? SIMD2(-input.stick.y, input.stick.x) : SIMD2(input.stick.y, -input.stick.x)
        gamepad.apply(input, from: .left)
        return gamepad
    }
}
