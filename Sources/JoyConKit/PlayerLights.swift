/// The four lights on a Joy-Con's rail. Nintendo counts them from the top on an
/// upright Joy-Con and from the left on one held sideways:
/// https://www.nintendo.com/my/support/qa/detail/33822
public enum PlayerLights {
    /// Bit 0 is the light nearest the top of an upright Joy-Con, on both sides.
    public static func pattern(player: Int, side: Side, isSideways: Bool) -> UInt8 {
        let counted = UInt8((1 << min(max(player, 0), 4)) - 1)
        // Held sideways, the top of the right Joy-Con is on the right.
        guard isSideways, side == .right else { return counted }
        return (0..<4).reduce(0) { $0 | (counted >> $1 & 1) << (3 - $1) }
    }
}
