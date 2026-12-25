let rotationBiasAddress: UInt32 = 0x13040

/// What the gyro reads while lying still, measured at the factory, in degrees
/// per second. Nil when the values are missing or can't be right.
func parseRotationBias(_ block: FlashBlock) -> SIMD3<Float>? {
    func radians(_ offset: Int) -> Float { Float(bitPattern: littleEndian(block.data[offset..<offset + 4])) }
    let bias = SIMD3(radians(4), radians(8), radians(12)) * (180 / Float.pi)
    // Unwritten flash reads as all ones, which is not a number.
    guard [bias.x, bias.y, bias.z].allSatisfy({ abs($0) < 20 }) else { return nil }
    return bias
}
