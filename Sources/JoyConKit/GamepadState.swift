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

/// The optical sensor on the side of a Joy-Con. The position starts anywhere
/// and wraps around.
public struct MouseSample: Equatable, Sendable {
    let x, y: UInt16
    /// Under 256 on a surface and around 3000 in the air.
    let distance: UInt16
}

/// One input report from one Joy-Con. Held upright and pointing away from the
/// user, x is right, y is forward and z is up.
public struct JoyConInput: Equatable, Sendable {
    public internal(set) var buttons: Buttons
    public internal(set) var stick: SIMD2<Float>
    public let batteryVolts: Double
    var mouse: MouseSample?
    /// Multiples of gravity. At rest it points up.
    var acceleration = SIMD3<Float>.zero
    /// Degrees per second around each axis.
    var rotation = SIMD3<Float>.zero
    /// Different in every report, so two that read the same still count as two.
    var counter: UInt32 = 0
}

extension JoyConInput {
    private static let gravitiesPerUnit: Float = 8 / 32767
    private static let degreesPerUnit: Float = 2000 / 32767

    init?(report data: Data, side: Side, calibration: StickCalibration, rotationBias: SIMD3<Float> = .zero) {
        let bytes = [UInt8](data)
        guard bytes.count >= 0x3C else { return nil }
        counter = littleEndian(bytes[0..<4])
        buttons = Buttons(rawValue: littleEndian(bytes[4..<8])).intersection(.on(side))
        let raw = unpackStick(side == .left ? bytes[0x0A..<0x0D] : bytes[0x0D..<0x10])
        stick = calibration.normalize(raw)
        batteryVolts = Double(littleEndian(bytes[0x1F..<0x21])) / 1000
        func word(_ offset: Int) -> UInt16 { UInt16(littleEndian(bytes[offset..<offset + 2])) }
        func vector(_ offset: Int) -> SIMD3<Float> {
            SIMD3(word(offset), word(offset + 2), word(offset + 4)).map { Float(Int16(bitPattern: $0)) }
        }
        mouse = MouseSample(x: word(0x10), y: word(0x12), distance: word(0x16))
        acceleration = vector(0x30) * Self.gravitiesPerUnit
        rotation = vector(0x36) * Self.degreesPerUnit - rotationBias
    }
}

private extension SIMD3 {
    func map<T: SIMDScalar>(_ transform: (Scalar) -> T) -> SIMD3<T> {
        SIMD3<T>(transform(x), transform(y), transform(z))
    }
}

/// Both Joy-Cons merged into one gamepad.
public struct GamepadState: Equatable, Sendable {
    private var left, right: JoyConInput?

    public init() {}

    public var buttons: Buttons { (left?.buttons ?? []).union(right?.buttons ?? []) }
    public var leftStick: SIMD2<Float> { stick(.left) }
    public var rightStick: SIMD2<Float> { stick(.right) }

    /// The latest report from one side, or nil when it isn't connected.
    func input(_ side: Side) -> JoyConInput? {
        side == .left ? left : right
    }

    func stick(_ side: Side) -> SIMD2<Float> {
        input(side)?.stick ?? .zero
    }

    public mutating func apply(_ input: JoyConInput, from side: Side) {
        set(input, side: side)
    }

    /// The same state with every other button let go.
    func keeping(_ buttons: Buttons) -> GamepadState {
        var state = self
        state.left?.buttons.formIntersection(buttons)
        state.right?.buttons.formIntersection(buttons)
        return state
    }

    /// The same state with these buttons let go and these sticks centered.
    func releasing(_ buttons: Buttons, sticks: Set<Side>) -> GamepadState {
        var state = self
        state.left?.buttons.subtract(buttons)
        state.right?.buttons.subtract(buttons)
        if sticks.contains(.left) { state.left?.stick = .zero }
        if sticks.contains(.right) { state.right?.stick = .zero }
        return state
    }

    /// Releases everything a disconnected Joy-Con was holding.
    public mutating func clear(_ side: Side) {
        set(nil, side: side)
    }

    private mutating func set(_ input: JoyConInput?, side: Side) {
        switch side {
        case .left: left = input
        case .right: right = input
        }
    }
}
