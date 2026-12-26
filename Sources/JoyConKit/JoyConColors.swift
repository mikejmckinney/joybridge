/// The colors a Joy-Con was made in, as stored in its own memory.
public struct JoyConColors: Equatable, Sendable {
    public struct RGB: Equatable, Sendable {
        public let red, green, blue: UInt8
    }

    public let body: RGB
    /// The rail and the ring around the stick.
    public let accent: RGB

    /// This block starts with the serial number, so its contents stay out of the log.
    static let address: UInt32 = 0x13000

    /// The offsets are from memory_layout.md in
    /// https://github.com/ndeadly/switch2_controller_research.
    init?(_ block: FlashBlock) {
        // Unwritten flash reads as one value all the way through.
        guard Set(block.data[0x19..<0x22]).count > 1 else { return nil }
        func color(_ offset: Int) -> RGB {
            RGB(red: block.data[offset], green: block.data[offset + 1], blue: block.data[offset + 2])
        }
        body = color(0x19)
        accent = color(0x1F)
    }
}
