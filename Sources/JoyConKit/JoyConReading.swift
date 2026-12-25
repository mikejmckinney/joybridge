/// What one Joy-Con is doing right now, for the input tester.
public struct JoyConReading: Equatable, Sendable {
    /// Named as in the key map.
    public let pressed: Set<String>
    /// Each axis goes from -1 to 1, with up and right positive.
    public let stick: SIMD2<Float>
    /// Degrees per second.
    public let turning: Float
    /// Whether the mouse sensor sees something close enough to work on.
    public let isOnSurface: Bool
}

extension GamepadState {
    /// Nil while that Joy-Con isn't connected.
    public func reading(_ side: Side) -> JoyConReading? {
        guard let input = input(side) else { return nil }
        return JoyConReading(
            pressed: KeyMap.names(of: input.buttons), stick: input.stick, turning: length(input.rotation),
            isOnSurface: input.mouse.map { $0.distance > 0 && $0.distance < InputMapper.touchDistance } ?? false
        )
    }
}
