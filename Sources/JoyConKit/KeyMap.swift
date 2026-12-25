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
        public var up, down, left, right: String?
        /// True moves the pointer instead of pressing keys.
        public var mouse: Bool?

        private enum CodingKeys: String, CodingKey, CaseIterable {
            case up, down, left, right, mouse
        }
    }

    public var buttons: [String: String]
    public var leftStick: Stick
    public var rightStick: Stick
    /// Pointer speed at full stick tilt, in points per second.
    public var mouseSpeed: Float
    /// Scrolling speed at full stick tilt in mouse mode, in points per second.
    public var scrollSpeed: Float
    /// Points the pointer moves for each count of the mouse sensor.
    public var sensorSpeed: Float
    /// Points the pointer moves for each degree the Joy-Con turns.
    public var gyroSpeed: Float
    /// How far a game's view turns for each degree the Joy-Con turns, once the
    /// next two settings match the game.
    public var gyroStickSpeed: Float
    /// The stick tilt that the game starts to notice, from 0 to 1.
    public var gyroStickStart: Float
    /// Degrees per second the game turns with the stick all the way over.
    public var gyroStickFullTurn: Float
    /// Hold this button to aim with the gyro. Empty means always.
    public var gyroButton: String

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case buttons, leftStick, rightStick, mouseSpeed, scrollSpeed, sensorSpeed, gyroSpeed,
             gyroStickSpeed, gyroStickStart, gyroStickFullTurn, gyroButton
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
        mouseSpeed: 1200,
        scrollSpeed: 1200,
        sensorSpeed: 0.7,
        gyroSpeed: 30,
        gyroStickSpeed: 1,
        gyroStickStart: 0.12,
        gyroStickFullTurn: 180,
        gyroButton: "zl"
    )

    /// The names of the buttons on one Joy-Con, for a settings window.
    public static func buttons(on side: Side) -> [String] {
        let names = [
            "up", "down", "left", "right", "a", "b", "x", "y", "l", "zl", "r", "zr",
            "leftStick", "rightStick", "minus", "plus", "capture", "home", "c",
            "leftSL", "leftSR", "rightSL", "rightSR",
        ]
        return names.filter { buttonNames[$0].map(Buttons.on(side).contains) == true }
    }

    static func names(of buttons: Buttons) -> Set<String> {
        Set(buttonNames.filter { buttons.contains($0.value) }.keys)
    }

    /// The names of everything a button can press, in groups.
    public static let keyGroups = [
        ["leftmouse", "rightmouse", "middlemouse"],
        ["return", "space", "escape", "tab", "delete", "up", "down", "left", "right"],
        ["shift", "control", "option", "command", "rightshift", "rightcontrol", "rightoption", "rightcommand"],
        "abcdefghijklmnopqrstuvwxyz".map(String.init),
        "1234567890-=[];',./\\`".map(String.init),
        (1...12).map { "f\($0)" },
    ]

    func stick(_ side: Side) -> Stick {
        side == .left ? leftStick : rightStick
    }

    /// For the log.
    public var gyroSummary: String {
        "the game notices a tilt of \(gyroStickStart) and turns \(gyroStickFullTurn) degrees a second"
    }

    /// What each number may be. The settings window offers the same ranges.
    public static let mouseSpeeds: ClosedRange<Float> = 100...4000
    public static let scrollSpeeds: ClosedRange<Float> = 100...4000
    public static let sensorSpeeds: ClosedRange<Float> = 0.1...3
    public static let gyroSpeeds: ClosedRange<Float> = 5...100
    public static let gyroStickSpeeds: ClosedRange<Float> = 0.25...4
    public static let gyroStickStarts: ClosedRange<Float> = 0...0.6
    public static let gyroStickFullTurns: ClosedRange<Float> = 30...1000

    /// The same map with every number pulled into its range. Saved files and
    /// typed numbers go through this, so a typo can't break the pointer.
    public func withinLimits() -> KeyMap {
        var map = self
        func limit(_ number: WritableKeyPath<KeyMap, Float>, to range: ClosedRange<Float>) {
            let value = map[keyPath: number]
            map[keyPath: number] = value.isFinite
                ? min(max(value, range.lowerBound), range.upperBound) : KeyMap.standard[keyPath: number]
        }
        limit(\.mouseSpeed, to: Self.mouseSpeeds)
        limit(\.scrollSpeed, to: Self.scrollSpeeds)
        limit(\.sensorSpeed, to: Self.sensorSpeeds)
        limit(\.gyroSpeed, to: Self.gyroSpeeds)
        limit(\.gyroStickSpeed, to: Self.gyroStickSpeeds)
        limit(\.gyroStickStart, to: Self.gyroStickStarts)
        limit(\.gyroStickFullTurn, to: Self.gyroStickFullTurns)
        return map
    }

    /// The button that turns the gyro on. Empty when it always is.
    func gyroHold() throws -> Buttons {
        gyroButton.isEmpty ? [] : try button(named: gyroButton)
    }

    public static func load(from data: Data) throws -> KeyMap {
        do {
            return try JSONDecoder().decode(KeyMap.self, from: data).withinLimits()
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
        // Files written before these settings existed don't have them.
        let standard = KeyMap.standard
        scrollSpeed = try fields.decodeIfPresent(Float.self, forKey: .scrollSpeed) ?? standard.scrollSpeed
        sensorSpeed = try fields.decodeIfPresent(Float.self, forKey: .sensorSpeed) ?? standard.sensorSpeed
        gyroSpeed = try fields.decodeIfPresent(Float.self, forKey: .gyroSpeed) ?? standard.gyroSpeed
        gyroStickSpeed = try fields.decodeIfPresent(Float.self, forKey: .gyroStickSpeed) ?? standard.gyroStickSpeed
        gyroStickStart = try fields.decodeIfPresent(Float.self, forKey: .gyroStickStart) ?? standard.gyroStickStart
        gyroStickFullTurn = try fields.decodeIfPresent(Float.self, forKey: .gyroStickFullTurn)
            ?? standard.gyroStickFullTurn
        gyroButton = try fields.decodeIfPresent(String.self, forKey: .gyroButton) ?? standard.gyroButton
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

/// Works out which keys and mouse buttons a gamepad state holds down, and how
/// the pointer moves.
public struct InputMapper {
    private struct Direction {
        let side: Side
        let input: HostInput
        let tilt: (SIMD2<Float>) -> Float
    }

    private static let pressTilt: Float = 0.4
    /// Lower than `pressTilt`, so a stick resting near the edge doesn't chatter.
    private static let releaseTilt: Float = 0.3
    /// A Joy-Con becomes a mouse closer than the first distance and stops
    /// being one beyond the second.
    static let touchDistance: UInt16 = 256
    private static let liftDistance: UInt16 = 1000

    private let keys: [Buttons: HostInput]
    private let directions: [Direction]
    private let isMouseModeOn: Bool
    private let isGyroOn: Bool
    /// Empty when the gyro aims all the time.
    private let gyroButton: Buttons
    private var pointer: PointerMotion
    /// The Joy-Cons lying on a surface, in mouse mode.
    private var surfaces: Set<Side> = []
    /// What each held button does, settled when it went down. Otherwise lifting
    /// a Joy-Con off the desk would turn a held right click into a left one.
    private var actions: [Buttons: HostInput?] = [:]
    private var held: Set<HostInput> = []

    /// - Parameters:
    ///   - mouseMode: lets a Joy-Con on a surface work as a mouse.
    ///   - gyroAiming: lets turning the right Joy-Con move the pointer.
    public init(_ map: KeyMap, mouseMode: Bool = false, gyroAiming: Bool = false) throws {
        keys = try Dictionary(uniqueKeysWithValues: map.buttons.map {
            (try button(named: $0), try hostInput(named: $1))
        })
        directions = try Side.allCases.flatMap { side in
            let stick = map.stick(side)
            let tilts: [(String?, (SIMD2<Float>) -> Float)] = [
                (stick.up, { $0.y }), (stick.down, { -$0.y }), (stick.left, { -$0.x }), (stick.right, { $0.x }),
            ]
            return try tilts.compactMap { key, tilt in
                try key.map { Direction(side: side, input: try hostInput(named: $0), tilt: tilt) }
            }
        }
        gyroButton = try map.gyroHold()
        isMouseModeOn = mouseMode
        isGyroOn = gyroAiming
        pointer = PointerMotion(map)
    }

    /// The presses and releases that take the host from the last state to this one.
    public mutating func update(_ state: GamepadState) -> [HostInputChange] {
        surfaces = isMouseModeOn ? Set(Side.allCases.filter { isOnSurface(state.input($0)?.mouse, side: $0) }) : []
        pointer.update(
            state, surfaces: surfaces,
            isAiming: isGyroOn && !surfaces.contains(.right) && state.buttons.contains(gyroButton)
        )

        var clicks: [Buttons: HostInput] = [:]
        for side in surfaces {
            for (button, click) in Self.clicks(side) { clicks[button] = .mouse(click) }
        }
        var newActions: [Buttons: HostInput?] = [:]
        for button in buttonNames.values where state.buttons.contains(button) {
            newActions[button] = .some(actions[button] ?? (clicks[button] ?? keys[button]))
        }
        actions = newActions
        var wanted = Set(actions.values.compactMap { $0 })
        for direction in directions where !surfaces.contains(direction.side) {
            let threshold = held.contains(direction.input) ? Self.releaseTilt : Self.pressTilt
            if direction.tilt(state.stick(direction.side)) >= threshold { wanted.insert(direction.input) }
        }

        let released = held.subtracting(wanted).map { HostInputChange(input: $0, isDown: false) }
        let added = wanted.subtracting(held).map { HostInputChange(input: $0, isDown: true) }
        held = wanted
        return released + added
    }

    public mutating func releaseAll() -> [HostInputChange] {
        update(GamepadState())
    }

    /// Whether `advance` has anything left to move.
    public var isPointerActive: Bool { pointer.isActive }

    /// Pointer movement and scrolling for the time since the last call.
    public mutating func advance(by elapsed: TimeInterval) -> PointerStep {
        pointer.advance(by: Float(elapsed))
    }

    private func isOnSurface(_ sample: MouseSample?, side: Side) -> Bool {
        guard let sample, sample.distance > 0 else { return false }
        return sample.distance < (surfaces.contains(side) ? Self.liftDistance : Self.touchDistance)
    }

    /// The buttons under the fingers when a Joy-Con lies on its side, as on a
    /// Switch 2.
    private static func clicks(_ side: Side) -> [Buttons: MouseButton] {
        switch side {
        case .left: [.l: .left, .zl: .right, .leftStick: .middle]
        case .right: [.r: .left, .zr: .right, .rightStick: .middle]
        }
    }
}

private func button(named name: String) throws -> Buttons {
    guard let button = buttonNames[name] else {
        throw KeyMapError(errorDescription: "keymap.json: there is no button named \"\(name)\". "
            + "Buttons are \(buttonNames.keys.sorted().joined(separator: ", ")).")
    }
    return button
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
