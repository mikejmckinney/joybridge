/// Turns raw 12-bit stick readings into -1...1, with up and right positive.
struct StickCalibration: Equatable {
    struct Axis: Equatable {
        /// Resting value, then the travel above and below it.
        let neutral, above, below: Float

        func normalize(_ raw: UInt16) -> Float {
            let offset = Float(raw) - neutral
            return max(-1, min(1, offset / (offset < 0 ? below : above)))
        }
    }

    static let factoryAddress: UInt32 = 0x13080
    static let userAddress: UInt32 = 0x1FC040

    /// Used when a Joy-Con doesn't return its own numbers. A captured right
    /// Joy-Con 2 has 1179 to 1209 of travel, so 1150 still reaches full tilt.
    static let typical = StickCalibration(
        x: Axis(neutral: 2048, above: 1150, below: 1150),
        y: Axis(neutral: 2048, above: 1150, below: 1150)
    )

    let x, y: Axis

    init(x: Axis, y: Axis) {
        self.x = x
        self.y = y
    }

    /// Both Joy-Cons keep their only stick in the slot named "primary".
    init?(factory block: FlashBlock) {
        self.init(packed: block.data[0x28..<0x31])
    }

    /// Nil unless the owner has calibrated the stick on a console.
    init?(user block: FlashBlock) {
        guard block.data[0] == 0xB2, block.data[1] == 0xA1 else { return nil }
        self.init(packed: block.data[2..<11])
    }

    private init?(packed: ArraySlice<UInt8>) {
        let bytes = [UInt8](packed)
        let neutral = unpackStick(bytes[0...2])
        let above = unpackStick(bytes[3...5])
        let below = unpackStick(bytes[6...8])
        let values = [neutral.x, neutral.y, above.x, above.y, below.x, below.y]
        // Unwritten flash reads as all ones.
        guard values.allSatisfy({ $0 > 0 && $0 < 0xFFF }) else { return nil }
        x = Axis(neutral: Float(neutral.x), above: Float(above.x), below: Float(below.x))
        y = Axis(neutral: Float(neutral.y), above: Float(above.y), below: Float(below.y))
    }

    func normalize(_ raw: (x: UInt16, y: UInt16)) -> SIMD2<Float> {
        SIMD2(x.normalize(raw.x), y.normalize(raw.y))
    }
}

/// Two 12-bit values packed into three bytes.
func unpackStick(_ bytes: ArraySlice<UInt8>) -> (x: UInt16, y: UInt16) {
    let packed = littleEndian(bytes)
    return (UInt16(packed & 0xFFF), UInt16(packed >> 12 & 0xFFF))
}
