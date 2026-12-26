/// Keeps what was already held when output starts from acting on the Mac until
/// it is let go. Otherwise ending a pause with B down would press its key.
public struct HeldInput {
    /// Above what a worn stick may show at rest.
    private static let restingTilt: Float = 0.35

    private var buttons: Buttons
    private var sticks: Set<Side>

    public init(_ state: GamepadState = GamepadState()) {
        buttons = state.buttons
        sticks = Set(Side.allCases.filter { length(state.stick($0)) > Self.restingTilt })
    }

    /// The state without the held parts.
    public mutating func remove(from state: GamepadState) -> GamepadState {
        guard !buttons.isEmpty || !sticks.isEmpty else { return state }
        buttons.formIntersection(state.buttons)
        sticks = sticks.filter { length(state.stick($0)) > Self.restingTilt }
        return state.releasing(buttons, sticks: sticks)
    }
}
