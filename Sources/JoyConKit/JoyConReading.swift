/// How one Joy-Con is being moved right now, for the sensor view.
public struct JoyConReading: Equatable, Sendable {
    /// Each axis goes from -1 to 1, with up and right positive.
    public let stick: SIMD2<Float>
    /// Degrees per second.
    public let turning: Float
}

extension GamepadState {
    /// Nil while that Joy-Con isn't connected.
    public func reading(_ side: Side) -> JoyConReading? {
        input(side).map { JoyConReading(stick: $0.stick, turning: length($0.rotation)) }
    }

    /// The held buttons, named as in the key map.
    public var pressed: Set<String> { KeyMap.names(of: buttons) }

    /// The Joy-Cons lying on a surface. One becomes a mouse closer than the
    /// first distance and stays one up to the second.
    /// - Parameter last: the ones that were on a surface a moment ago.
    public func surfaces(after last: Set<Side>) -> Set<Side> {
        Set(Side.allCases.filter { side in
            guard let distance = input(side)?.mouse?.distance, distance > 0 else { return false }
            return distance < (last.contains(side) ? 1000 : 256)
        })
    }
}
