import Foundation

/// The gamepad other apps see: an Xbox Series controller over Bluetooth.
/// Games already have button maps for it, and its reports need no handshake.
public enum XboxReport {
    public static let vendorID: UInt32 = 0x045E
    public static let productID: UInt32 = 0x0B13

    /// Buttons go by position, so B, the bottom button, acts as the Xbox A.
    private static let layout: [(Buttons, byte: Int, bit: UInt8)] = [
        (.b, 14, 0x01), (.a, 14, 0x02), (.y, 14, 0x08), (.x, 14, 0x10),
        (.l, 14, 0x40), (.r, 14, 0x80),
        (.minus, 15, 0x04), (.plus, 15, 0x08), (.home, 15, 0x10),
        (.leftStick, 15, 0x20), (.rightStick, 15, 0x40),
        (.capture, 16, 0x01),
    ]

    private static let names: [Buttons: String] = [
        .b: "A", .a: "B", .y: "X", .x: "Y", .l: "LB", .r: "RB", .zl: "LT", .zr: "RT",
        .minus: "View", .plus: "Menu", .home: "Xbox", .capture: "Share",
        .leftStick: "LS", .rightStick: "RS",
        .up: "D-pad ↑", .down: "D-pad ↓", .left: "D-pad ←", .right: "D-pad →",
    ]

    /// What an Xbox controller calls the button that a Joy-Con button acts as.
    /// Nil when games never see it.
    /// - Parameters:
    ///   - name: as in the key map.
    ///   - isSideways: whether each Joy-Con is a gamepad of its own.
    public static func label(for name: String, isSideways: Bool) -> String? {
        guard let button = KeyMap.button(named: name) else { return nil }
        guard isSideways else { return names[button] }
        return GamepadState.sidewaysButtons[button].flatMap { names[$0] }
    }

    /// - Parameter rightStick: replaces the one in `state`.
    public static func encode(_ state: GamepadState, rightStick: SIMD2<Float>? = nil) -> Data {
        let rightStick = rightStick ?? state.rightStick
        var report = [UInt8](repeating: 0, count: 17)
        report[0] = 1
        let axes = [state.leftStick.x, -state.leftStick.y, rightStick.x, -rightStick.y]
        for (index, axis) in axes.enumerated() {
            store(UInt16((min(1, max(-1, axis)) + 1) / 2 * 65535), in: &report, at: 1 + index * 2)
        }
        store(state.buttons.contains(.zl) ? 1023 : 0, in: &report, at: 9)
        store(state.buttons.contains(.zr) ? 1023 : 0, in: &report, at: 11)
        report[13] = hat(state.buttons)
        for (button, byte, bit) in layout where state.buttons.contains(button) {
            report[byte] |= bit
        }
        return Data(report)
    }

    /// A rumble request from a game, or nil for any other report. Strengths
    /// are percentages and times are hundredths of a second. The trigger motors
    /// have no match on a Joy-Con, and pauses between repeats are played through.
    public static func decodeRumble(_ report: Data) -> (rumble: Rumble, duration: TimeInterval)? {
        let bytes = [UInt8](report)
        guard bytes.count >= 9, bytes[0] == 3 else { return nil }
        let motors = bytes[1]
        let strong = motors & 0x02 == 0 ? 0 : Float(bytes[4]) / 100
        let weak = motors & 0x01 == 0 ? 0 : Float(bytes[5]) / 100
        let once = Double(bytes[6]) + Double(bytes[7])
        return (Rumble(low: strong, high: weak), once * Double(Int(bytes[8]) + 1) / 100)
    }

    /// 1 is up, then clockwise to 8. 0 is centered.
    private static func hat(_ buttons: Buttons) -> UInt8 {
        let x = (buttons.contains(.right) ? 1 : 0) - (buttons.contains(.left) ? 1 : 0)
        let y = (buttons.contains(.up) ? 1 : 0) - (buttons.contains(.down) ? 1 : 0)
        switch (x, y) {
        case (0, 1): return 1
        case (1, 1): return 2
        case (1, 0): return 3
        case (1, -1): return 4
        case (0, -1): return 5
        case (-1, -1): return 6
        case (-1, 0): return 7
        case (-1, 1): return 8
        default: return 0
        }
    }

    private static func store(_ value: UInt16, in report: inout [UInt8], at index: Int) {
        report[index] = UInt8(value & 0xFF)
        report[index + 1] = UInt8(value >> 8)
    }

    public static let descriptor = Data([
        0x05, 0x01, 0x09, 0x05, 0xA1, 0x01, 0x85, 0x01, // Gamepad, report 1
        0x09, 0x01, 0xA1, 0x00, 0x09, 0x30, 0x09, 0x31, // Left stick
        0x15, 0x00, 0x27, 0xFF, 0xFF, 0x00, 0x00, 0x95, 0x02, 0x75, 0x10, 0x81, 0x02, 0xC0,
        0x09, 0x01, 0xA1, 0x00, 0x09, 0x32, 0x09, 0x35, // Right stick
        0x15, 0x00, 0x27, 0xFF, 0xFF, 0x00, 0x00, 0x95, 0x02, 0x75, 0x10, 0x81, 0x02, 0xC0,
        0x05, 0x02, 0x09, 0xC5, 0x15, 0x00, 0x26, 0xFF, 0x03, 0x95, 0x01, 0x75, 0x0A, 0x81, 0x02, // Left trigger
        0x15, 0x00, 0x25, 0x00, 0x75, 0x06, 0x95, 0x01, 0x81, 0x03,
        0x05, 0x02, 0x09, 0xC4, 0x15, 0x00, 0x26, 0xFF, 0x03, 0x95, 0x01, 0x75, 0x0A, 0x81, 0x02, // Right trigger
        0x15, 0x00, 0x25, 0x00, 0x75, 0x06, 0x95, 0x01, 0x81, 0x03,
        0x05, 0x01, 0x09, 0x39, 0x15, 0x01, 0x25, 0x08, 0x35, 0x00, 0x46, 0x3B, 0x01, 0x66, 0x14, 0x00, // D-pad
        0x75, 0x04, 0x95, 0x01, 0x81, 0x42, 0x75, 0x04, 0x95, 0x01, 0x15, 0x00, 0x25, 0x00,
        0x35, 0x00, 0x45, 0x00, 0x65, 0x00, 0x81, 0x03,
        0x05, 0x09, 0x19, 0x01, 0x29, 0x0F, 0x15, 0x00, 0x25, 0x01, 0x75, 0x01, 0x95, 0x0F, 0x81, 0x02, // Buttons
        0x15, 0x00, 0x25, 0x00, 0x75, 0x01, 0x95, 0x01, 0x81, 0x03,
        0x05, 0x0C, 0x0A, 0xB2, 0x00, 0x15, 0x00, 0x25, 0x01, 0x95, 0x01, 0x75, 0x01, 0x81, 0x02, // Share
        0x15, 0x00, 0x25, 0x00, 0x75, 0x07, 0x95, 0x01, 0x81, 0x03,
        0x05, 0x0F, 0x09, 0x21, 0x85, 0x03, 0xA1, 0x02, // Rumble, report 3
        0x09, 0x97, 0x15, 0x00, 0x25, 0x01, 0x75, 0x04, 0x95, 0x01, 0x91, 0x02, // Which motors
        0x15, 0x00, 0x25, 0x00, 0x75, 0x04, 0x95, 0x01, 0x91, 0x03,
        0x09, 0x70, 0x15, 0x00, 0x25, 0x64, 0x75, 0x08, 0x95, 0x04, 0x91, 0x02, // Strengths
        0x09, 0x50, 0x66, 0x01, 0x10, 0x55, 0x0E, 0x15, 0x00, 0x26, 0xFF, 0x00, 0x75, 0x08, 0x95, 0x01, 0x91, 0x02,
        0x09, 0xA7, 0x15, 0x00, 0x26, 0xFF, 0x00, 0x75, 0x08, 0x95, 0x01, 0x91, 0x02, 0x65, 0x00, 0x55, 0x00,
        0x09, 0x7C, 0x15, 0x00, 0x26, 0xFF, 0x00, 0x75, 0x08, 0x95, 0x01, 0x91, 0x02, 0xC0, // Repeats
        0xC0,
    ])
}
