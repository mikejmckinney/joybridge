/// The buttons that games see on an Xbox controller.
public enum XboxButton: String, Codable, CaseIterable, Sendable {
    case a, b, x, y, lb, rb, lt, rt, ls, rs, up, down, left, right, view, menu, xbox, share

    public var label: String {
        switch self {
        case .a, .b, .x, .y, .lb, .rb, .lt, .rt, .ls, .rs: rawValue.uppercased()
        case .up: "D-pad ↑"
        case .down: "D-pad ↓"
        case .left: "D-pad ←"
        case .right: "D-pad →"
        case .view, .menu, .xbox, .share: rawValue.capitalized
        }
    }
}

/// Which gamepad button each Joy-Con button presses.
public struct GamepadMap: Equatable, Sendable {
    /// By the names of the key map. One that is missing does nothing.
    public var buttons: [String: XboxButton]

    /// For both Joy-Cons as one gamepad. Buttons go by position, so B, the
    /// bottom one, is the Xbox A.
    public static let standard = GamepadMap(buttons: [
        "b": .a, "a": .b, "y": .x, "x": .y, "l": .lb, "r": .rb, "zl": .lt, "zr": .rt,
        "leftStick": .ls, "rightStick": .rs, "up": .up, "down": .down, "left": .left, "right": .right,
        "minus": .view, "plus": .menu, "home": .xbox, "capture": .share,
    ])

    /// For one Joy-Con held sideways with SL and SR on top, by position in that
    /// grip. The two Joy-Cons share no button, so one map does for both.
    public static let sideways = GamepadMap(buttons: [
        "left": .a, "down": .b, "up": .x, "right": .y, "leftSL": .lb, "leftSR": .rb, "l": .lt, "zl": .rt,
        "leftStick": .ls, "minus": .menu, "capture": .view,
        "a": .a, "x": .b, "b": .x, "y": .y, "rightSL": .lb, "rightSR": .rb, "r": .lt, "zr": .rt,
        "rightStick": .ls, "plus": .menu, "c": .view, "home": .xbox,
    ])

    func pressed(by state: GamepadState) -> Set<XboxButton> {
        Set(state.pressed.compactMap { buttons[$0] })
    }
}

extension GamepadMap: Codable {
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        buttons = try container.decode([String: XboxButton].self)
        guard let stray = buttons.keys.sorted().first(where: { KeyMap.button(named: $0) == nil }) else { return }
        throw DecodingError.dataCorruptedError(in: container, debugDescription: "there is no button named \"\(stray)\"")
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(buttons)
    }
}
