import Foundation

public struct Buttons: OptionSet, Hashable, Sendable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }

    public static let y = Buttons(rawValue: 1 << 0)
    public static let x = Buttons(rawValue: 1 << 1)
    public static let b = Buttons(rawValue: 1 << 2)
    public static let a = Buttons(rawValue: 1 << 3)
    public static let rightSR = Buttons(rawValue: 1 << 4)
    public static let rightSL = Buttons(rawValue: 1 << 5)
    public static let r = Buttons(rawValue: 1 << 6)
    public static let zr = Buttons(rawValue: 1 << 7)
    public static let minus = Buttons(rawValue: 1 << 8)
    public static let plus = Buttons(rawValue: 1 << 9)
    public static let rightStick = Buttons(rawValue: 1 << 10)
    public static let leftStick = Buttons(rawValue: 1 << 11)
    public static let home = Buttons(rawValue: 1 << 12)
    public static let capture = Buttons(rawValue: 1 << 13)
    public static let c = Buttons(rawValue: 1 << 14)
    public static let down = Buttons(rawValue: 1 << 16)
    public static let up = Buttons(rawValue: 1 << 17)
    public static let right = Buttons(rawValue: 1 << 18)
    public static let left = Buttons(rawValue: 1 << 19)
    public static let leftSR = Buttons(rawValue: 1 << 20)
    public static let leftSL = Buttons(rawValue: 1 << 21)
    public static let l = Buttons(rawValue: 1 << 22)
    public static let zl = Buttons(rawValue: 1 << 23)

    /// The buttons that exist on one Joy-Con.
    static func on(_ side: Side) -> Buttons {
        switch side {
        case .left:
            [.minus, .leftStick, .capture, .down, .up, .right, .left, .leftSR, .leftSL, .l, .zl]
        case .right:
            [.y, .x, .b, .a, .rightSR, .rightSL, .r, .zr, .plus, .rightStick, .home, .c]
        }
    }
}

/// One input report from one Joy-Con.
public struct JoyConInput: Equatable, Sendable {
    public let buttons: Buttons
    public let stick: SIMD2<Float>
    public let batteryVolts: Double
}

extension JoyConInput {
    init?(report data: Data, side: Side, calibration: StickCalibration) {
        let bytes = [UInt8](data)
        guard bytes.count >= 0x21 else { return nil }
        buttons = Buttons(rawValue: littleEndian(bytes[4..<8])).intersection(.on(side))
        let raw = unpackStick(side == .left ? bytes[0x0A..<0x0D] : bytes[0x0D..<0x10])
        stick = calibration.normalize(raw)
        batteryVolts = Double(littleEndian(bytes[0x1F..<0x21])) / 1000
    }
}

/// Both Joy-Cons merged into one gamepad.
public struct GamepadState: Equatable, Sendable {
    public private(set) var buttons: Buttons = []
    public private(set) var leftStick = SIMD2<Float>.zero
    public private(set) var rightStick = SIMD2<Float>.zero

    public init() {}

    public mutating func apply(_ input: JoyConInput, from side: Side) {
        set(buttons: input.buttons, stick: input.stick, side: side)
    }

    /// Releases everything a disconnected Joy-Con was holding.
    public mutating func clear(_ side: Side) {
        set(buttons: [], stick: .zero, side: side)
    }

    private mutating func set(buttons new: Buttons, stick: SIMD2<Float>, side: Side) {
        buttons = buttons.subtracting(.on(side)).union(new)
        switch side {
        case .left: leftStick = stick
        case .right: rightStick = stick
        }
    }
}
