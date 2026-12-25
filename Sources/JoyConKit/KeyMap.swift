import Foundation

public enum HostInput: Hashable, Sendable {
    /// A macOS virtual key code.
    case key(UInt16)
    case mouse(MouseButton)
}

public enum MouseButton: Hashable, Sendable {
    case left, right, middle
}

public struct HostInputChange: Equatable, Sendable {
    public let input: HostInput
    public let isDown: Bool
}

/// The user's key map, as stored in `keymap.json`.
public struct KeyMap: Codable, Equatable, Sendable {
    public struct Stick: Codable, Equatable, Sendable {
        var up, down, left, right: String?
        /// True moves the pointer instead of pressing keys.
        var mouse: Bool?

        private enum CodingKeys: String, CodingKey, CaseIterable {
            case up, down, left, right, mouse
        }
    }

    var buttons: [String: String]
    var leftStick: Stick
    var rightStick: Stick
    /// Pointer speed at full tilt, in points per second.
    var mouseSpeed: Float

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case buttons, leftStick, rightStick, mouseSpeed
    }

    public static let standard = KeyMap(
        buttons: [
            "a": "return", "b": "space", "x": "r", "y": "e",
            "l": "q", "r": "f", "zl": "rightmouse", "zr": "leftmouse",
            "up": "up", "down": "down", "left": "left", "right": "right",
            "plus": "escape", "minus": "tab", "leftStick": "shift", "rightStick": "c",
        ],
        leftStick: Stick(up: "w", down: "s", left: "a", right: "d"),
        rightStick: Stick(mouse: true),
        mouseSpeed: 1200
    )

    public static func load(from data: Data) throws -> KeyMap {
        do {
            return try JSONDecoder().decode(KeyMap.self, from: data)
        } catch let DecodingError.dataCorrupted(context), let DecodingError.typeMismatch(_, context),
                let DecodingError.keyNotFound(_, context), let DecodingError.valueNotFound(_, context) {
            let path = context.codingPath.map(\.stringValue).joined(separator: ".")
            throw KeyMapError(errorDescription: "keymap.json: \(path.isEmpty ? "" : "\(path): ")\(context.debugDescription)")
        }
    }

    public func json() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }
}

extension KeyMap {
    public init(from decoder: Decoder) throws {
        try rejectUnknownFields(in: decoder, known: CodingKeys.allCases)
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        buttons = try fields.decode([String: String].self, forKey: .buttons)
        leftStick = try fields.decode(Stick.self, forKey: .leftStick)
        rightStick = try fields.decode(Stick.self, forKey: .rightStick)
        mouseSpeed = try fields.decode(Float.self, forKey: .mouseSpeed)
    }
}

extension KeyMap.Stick {
    public init(from decoder: Decoder) throws {
        try rejectUnknownFields(in: decoder, known: CodingKeys.allCases)
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        up = try fields.decodeIfPresent(String.self, forKey: .up)
        down = try fields.decodeIfPresent(String.self, forKey: .down)
        left = try fields.decodeIfPresent(String.self, forKey: .left)
        right = try fields.decodeIfPresent(String.self, forKey: .right)
        mouse = try fields.decodeIfPresent(Bool.self, forKey: .mouse)
    }
}

/// Swift skips fields it doesn't know, which would hide a typo.
private func rejectUnknownFields(in decoder: Decoder, known: [some CodingKey]) throws {
    let names = known.map(\.stringValue)
    let fields = try decoder.container(keyedBy: AnyField.self).allKeys
    guard let stray = fields.first(where: { !names.contains($0.stringValue) }) else { return }
    throw DecodingError.dataCorrupted(DecodingError.Context(
        codingPath: decoder.codingPath,
        debugDescription: "there is no setting named \"\(stray.stringValue)\". "
            + "Settings are \(names.joined(separator: ", "))."
    ))
}

private struct AnyField: CodingKey {
    let stringValue: String
    let intValue: Int? = nil

    init?(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { nil }
}

public struct KeyMapError: LocalizedError, Equatable {
    public let errorDescription: String?
}

/// Works out which keys and mouse buttons a gamepad state holds down.
public struct InputMapper {
    private struct Direction {
        let input: HostInput
        let tilt: (GamepadState) -> Float
    }

    private static let pressTilt: Float = 0.4
    /// Lower than `pressTilt`, so a stick resting near the edge doesn't chatter.
    private static let releaseTilt: Float = 0.3
    private static let pointerDeadZone: Float = 0.12

    private let buttons: [(button: Buttons, input: HostInput)]
    private let directions: [Direction]
    private let pointerSticks: [(GamepadState) -> SIMD2<Float>]
    private let mouseSpeed: Float
    private var held: Set<HostInput> = []

    public init(_ map: KeyMap) throws {
        buttons = try map.buttons.map { name, key in
            guard let button = buttonNames[name] else {
                throw KeyMapError(errorDescription: "keymap.json: there is no button named \"\(name)\". "
                    + "Buttons are \(buttonNames.keys.sorted().joined(separator: ", ")).")
            }
            return (button, try hostInput(named: key))
        }
        var directions: [Direction] = []
        var pointerSticks: [(GamepadState) -> SIMD2<Float>] = []
        let sticks: [(KeyMap.Stick, (GamepadState) -> SIMD2<Float>)] = [
            (map.leftStick, { $0.leftStick }), (map.rightStick, { $0.rightStick }),
        ]
        for (stick, position) in sticks {
            if stick.mouse == true { pointerSticks.append(position) }
            let tilts: [(String?, (GamepadState) -> Float)] = [
                (stick.up, { position($0).y }), (stick.down, { -position($0).y }),
                (stick.left, { -position($0).x }), (stick.right, { position($0).x }),
            ]
            for case let (key?, tilt) in tilts {
                directions.append(Direction(input: try hostInput(named: key), tilt: tilt))
            }
        }
        self.directions = directions
        self.pointerSticks = pointerSticks
        mouseSpeed = map.mouseSpeed
    }

    /// The presses and releases that take the host from the last state to this one.
    public mutating func update(_ state: GamepadState) -> [HostInputChange] {
        var wanted = Set(buttons.filter { state.buttons.contains($0.button) }.map(\.input))
        for direction in directions {
            let threshold = held.contains(direction.input) ? Self.releaseTilt : Self.pressTilt
            if direction.tilt(state) >= threshold { wanted.insert(direction.input) }
        }
        let released = held.subtracting(wanted).map { HostInputChange(input: $0, isDown: false) }
        let pressed = wanted.subtracting(held).map { HostInputChange(input: $0, isDown: true) }
        held = wanted
        return released + pressed
    }

    public mutating func releaseAll() -> [HostInputChange] {
        update(GamepadState())
    }

    /// Pointer movement in points per second, with y pointing down like the screen.
    public func pointerVelocity(_ state: GamepadState) -> SIMD2<Float> {
        pointerSticks.reduce(.zero) { total, position in
            let tilt = position(state)
            let length = (tilt.x * tilt.x + tilt.y * tilt.y).squareRoot()
            guard length > Self.pointerDeadZone else { return total }
            let amount = min(1, (length - Self.pointerDeadZone) / (1 - Self.pointerDeadZone))
            // Squared, so small tilts aim precisely.
            let speed = amount * amount * mouseSpeed / length
            return total + SIMD2(tilt.x, -tilt.y) * speed
        }
    }
}

private func hostInput(named name: String) throws -> HostInput {
    guard let input = hostInputNames[name] else {
        throw KeyMapError(errorDescription: "keymap.json: there is no key named \"\(name)\". "
            + "Use a letter, digit or punctuation key, or one of "
            + "\(hostInputNames.keys.filter { $0.count > 1 }.sorted().joined(separator: ", ")).")
    }
    return input
}

private let buttonNames: [String: Buttons] = [
    "a": .a, "b": .b, "x": .x, "y": .y,
    "l": .l, "r": .r, "zl": .zl, "zr": .zr,
    "up": .up, "down": .down, "left": .left, "right": .right,
    "plus": .plus, "minus": .minus, "home": .home, "capture": .capture, "c": .c,
    "leftStick": .leftStick, "rightStick": .rightStick,
    "leftSL": .leftSL, "leftSR": .leftSR, "rightSL": .rightSL, "rightSR": .rightSR,
]

/// Key codes from Carbon's `HIToolbox/Events.h`. They name positions on a US
/// keyboard, whatever layout is active.
private let hostInputNames: [String: HostInput] = {
    let keys: [String: UInt16] = [
        "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9,
        "b": 11, "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17, "o": 31, "u": 32,
        "i": 34, "p": 35, "l": 37, "j": 38, "k": 40, "n": 45, "m": 46,
        "1": 18, "2": 19, "3": 20, "4": 21, "5": 23, "6": 22, "7": 26, "8": 28, "9": 25, "0": 29,
        "=": 24, "-": 27, "]": 30, "[": 33, "'": 39, ";": 41, "\\": 42, ",": 43, "/": 44, ".": 47, "`": 50,
        "return": 36, "tab": 48, "space": 49, "delete": 51, "escape": 53,
        "command": 55, "shift": 56, "option": 58, "control": 59,
        "rightcommand": 54, "rightshift": 60, "rightoption": 61, "rightcontrol": 62,
        "left": 123, "right": 124, "down": 125, "up": 126,
        "f1": 122, "f2": 120, "f3": 99, "f4": 118, "f5": 96, "f6": 97,
        "f7": 98, "f8": 100, "f9": 101, "f10": 109, "f11": 103, "f12": 111,
    ]
    var names = keys.mapValues { HostInput.key($0) }
    names["leftmouse"] = .mouse(.left)
    names["rightmouse"] = .mouse(.right)
    names["middlemouse"] = .mouse(.middle)
    return names
}()
