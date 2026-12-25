extension GamepadState {
    /// The small gamepad that one Joy-Con makes by itself, held sideways with
    /// SL and SR on top. Everything moves to where it is in that grip: the stick
    /// becomes the left stick, and the four buttons beside it A, B, X and Y.
    public func sideways(_ side: Side) -> GamepadState {
        var gamepad = GamepadState()
        guard let input = input(side) else { return gamepad }
        // Toward SL and SR is up now.
        let stick = side == .left ? SIMD2(-input.stick.y, input.stick.x) : SIMD2(input.stick.y, -input.stick.x)
        let buttons = Self.sidewaysButtons.filter { input.buttons.contains($0.key) }
        gamepad.apply(
            JoyConInput(buttons: Buttons(buttons.values), stick: stick, batteryVolts: input.batteryVolts), from: .left
        )
        return gamepad
    }

    /// Which button of a whole gamepad each one stands for.
    private static let sidewaysButtons: [Buttons: Buttons] = [
        .left: .b, .down: .a, .up: .y, .right: .x,
        .leftSL: .l, .leftSR: .r, .l: .zl, .zl: .zr,
        .leftStick: .leftStick, .minus: .plus, .capture: .minus,

        .a: .b, .x: .a, .b: .y, .y: .x,
        .rightSL: .l, .rightSR: .r, .r: .zl, .zr: .zr,
        .rightStick: .leftStick, .plus: .plus, .c: .minus, .home: .home,
    ]
}
