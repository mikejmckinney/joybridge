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

/// What the buttons, sticks and sensors do, and how strongly the Joy-Cons shake.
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
    /// How much of its last speed a slow turn keeps with each report. It steadies
    /// a hand and makes aiming lag.
    public var gyroSmoothing: Float = 0
    /// Tilting up aims down.
    public var invertGyro = false
    /// Pushing a stick up moves the pointer down.
    public var invertPointer = false
    /// The page follows the stick, as it follows two fingers on a trackpad.
    public var naturalScrolling = false
    /// Tilts smaller than this count as none, for a stick that doesn't rest in
    /// the middle.
    public var leftDeadZone: Float = 0
    public var rightDeadZone: Float = 0
    /// A share of the strongest vibration that is safe for the motor.
    public var rumbleStrength: Float = 1

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case buttons, leftStick, rightStick, mouseSpeed, scrollSpeed, sensorSpeed, gyroSpeed,
             gyroStickSpeed, gyroStickStart, gyroStickFullTurn, gyroButton, gyroSmoothing,
             invertGyro, invertPointer, naturalScrolling, leftDeadZone, rightDeadZone, rumbleStrength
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

    static func button(named name: String) -> Buttons? { buttonNames[name] }

    static func names(of buttons: Buttons) -> Set<String> {
        Set(buttonNames.filter { buttons.contains($0.value) }.keys)
    }

    /// The names of everything a button can press, in groups.
    public static let keyGroups = [
        ["leftmouse", "rightmouse", "middlemouse"],
        ["return", "space", "escape", "tab", "delete", "up", "down", "left", "right"],
        ["home", "end", "pageup", "pagedown", "forwarddelete"],
        ["shift", "control", "option", "command", "rightshift", "rightcontrol", "rightoption", "rightcommand"],
        "abcdefghijklmnopqrstuvwxyz".map(String.init),
        "1234567890-=[];',./\\`".map(String.init),
        (1...12).map { "f\($0)" },
    ]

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
    public static let gyroSmoothings: ClosedRange<Float> = 0...0.9
    public static let deadZones: ClosedRange<Float> = 0...0.5
    public static let rumbleStrengths: ClosedRange<Float> = 0...1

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
        limit(\.gyroSmoothing, to: Self.gyroSmoothings)
        limit(\.leftDeadZone, to: Self.deadZones)
        limit(\.rightDeadZone, to: Self.deadZones)
        limit(\.rumbleStrength, to: Self.rumbleStrengths)
        return map
    }

    /// The button that turns the gyro on. Empty when it always is.
    func gyroHold() throws -> Buttons {
        gyroButton.isEmpty ? [] : try knownButton(named: gyroButton)
    }

    /// Throws for a button or key that doesn't exist, even one that does nothing
    /// now because its stick moves the pointer.
    func checkNames() throws {
        for (button, keys) in buttons {
            _ = try knownButton(named: button)
            _ = try hostInputs(named: keys)
        }
        for stick in [leftStick, rightStick] {
            for keys in [stick.up, stick.down, stick.left, stick.right].compactMap({ $0 }) {
                _ = try hostInputs(named: keys)
            }
        }
        _ = try gyroHold()
    }

    public static func load(from data: Data) throws -> KeyMap {
        try decodeSettings(KeyMap.self, from: data).withinLimits()
    }

    public func json() throws -> Data {
        try encodeSettings(self)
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
        gyroSmoothing = try fields.decodeIfPresent(Float.self, forKey: .gyroSmoothing) ?? standard.gyroSmoothing
        invertGyro = try fields.decodeIfPresent(Bool.self, forKey: .invertGyro) ?? standard.invertGyro
        invertPointer = try fields.decodeIfPresent(Bool.self, forKey: .invertPointer) ?? standard.invertPointer
        naturalScrolling = try fields.decodeIfPresent(Bool.self, forKey: .naturalScrolling)
            ?? standard.naturalScrolling
        leftDeadZone = try fields.decodeIfPresent(Float.self, forKey: .leftDeadZone) ?? standard.leftDeadZone
        rightDeadZone = try fields.decodeIfPresent(Float.self, forKey: .rightDeadZone) ?? standard.rightDeadZone
        rumbleStrength = try fields.decodeIfPresent(Float.self, forKey: .rumbleStrength) ?? standard.rumbleStrength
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
        let inputs: [HostInput]
        let tilt: (SIMD2<Float>) -> Float
    }

    private static let pressTilt: Float = 0.4
    /// Lower than `pressTilt`, so a stick resting near the edge doesn't chatter.
    private static let releaseTilt: Float = 0.3

    private let keys: [Buttons: [HostInput]]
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
    private var actions: [Buttons: [HostInput]] = [:]
    private var held: Set<HostInput> = []

    /// - Parameters:
    ///   - mouseMode: lets a Joy-Con on a surface work as a mouse.
    ///   - gyroAiming: lets turning the right Joy-Con move the pointer.
    public init(_ map: KeyMap, mouseMode: Bool = false, gyroAiming: Bool = false) throws {
        keys = try Dictionary(uniqueKeysWithValues: map.buttons.map {
            (try knownButton(named: $0), try hostInputs(named: $1))
        })
        directions = try Side.allCases.flatMap { side in
            let stick = map[stick: side]
            // Its keys stay in the map, for when it goes back to them.
            if stick.mouse == true { return [Direction]() }
            let tilts: [(String?, (SIMD2<Float>) -> Float)] = [
                (stick.up, { $0.y }), (stick.down, { -$0.y }), (stick.left, { -$0.x }), (stick.right, { $0.x }),
            ]
            return try tilts.compactMap { key, tilt in
                try key.map { Direction(side: side, inputs: try hostInputs(named: $0), tilt: tilt) }
            }
        }
        gyroButton = try map.gyroHold()
        isMouseModeOn = mouseMode
        isGyroOn = gyroAiming
        pointer = PointerMotion(map)
    }

    /// Switches to other settings. A held button keeps doing what it did until
    /// it is let go, so a slider can be dragged with the Joy-Con it changes.
    public mutating func use(_ map: KeyMap, mouseMode: Bool, gyroAiming: Bool) throws {
        var next = try InputMapper(map, mouseMode: mouseMode, gyroAiming: gyroAiming)
        next.surfaces = surfaces
        next.actions = actions
        next.held = held
        next.pointer = pointer
        next.pointer.map = map
        self = next
    }

    /// What a button does while its Joy-Con lies on a surface, or nil for the
    /// ones that keep their key.
    public static func surfaceClick(for name: String) -> MouseButton? {
        guard let button = buttonNames[name] else { return nil }
        return Side.allCases.lazy.compactMap { clicks($0)[button] }.first
    }

    /// The presses and releases that take the host from the last state to this
    /// one, in the order a hand would make them: Command goes down before C and
    /// up after it.
    public mutating func update(_ state: GamepadState) -> [HostInputChange] {
        surfaces = isMouseModeOn ? state.surfaces(after: surfaces) : []
        pointer.update(
            state, surfaces: surfaces,
            isAiming: isGyroOn && !surfaces.contains(.right) && state.buttons.contains(gyroButton)
        )

        var clicks: [Buttons: [HostInput]] = [:]
        for side in surfaces {
            for (button, click) in Self.clicks(side) { clicks[button] = [.mouse(click)] }
        }
        var newActions: [Buttons: [HostInput]] = [:]
        for button in buttonNames.values where state.buttons.contains(button) {
            newActions[button] = actions[button] ?? clicks[button] ?? keys[button] ?? []
        }
        actions = newActions
        var wanted = Set(actions.values.joined())
        for direction in directions where !surfaces.contains(direction.side) {
            let threshold = held.isSuperset(of: direction.inputs) ? Self.releaseTilt : Self.pressTilt
            if direction.tilt(state.stick(direction.side)) >= threshold { wanted.formUnion(direction.inputs) }
        }

        let released = held.subtracting(wanted), added = wanted.subtracting(held)
        held = wanted
        return (released.filter { !$0.isModifier } + released.filter(\.isModifier)).map { HostInputChange(input: $0, isDown: false) }
            + (added.filter(\.isModifier) + added.filter { !$0.isModifier }).map { HostInputChange(input: $0, isDown: true) }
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

    /// The buttons under the fingers when a Joy-Con lies on its side, as on a
    /// Switch 2.
    private static func clicks(_ side: Side) -> [Buttons: MouseButton] {
        switch side {
        case .left: [.l: .left, .zl: .right, .leftStick: .middle]
        case .right: [.r: .left, .zr: .right, .rightStick: .middle]
        }
    }
}

private func knownButton(named name: String) throws -> Buttons {
    guard let button = buttonNames[name] else {
        throw KeyMapError(errorDescription: "There is no button named \"\(name)\". "
            + "Buttons are \(buttonNames.keys.sorted().joined(separator: ", ")).")
    }
    return button
}

/// The keys of one name, or of a combination such as "command+c".
private func hostInputs(named names: String) throws -> [HostInput] {
    let parts = KeyMap.parts(of: names)
    return try (parts.isEmpty ? [names] : parts).map(hostInput)
}

private func hostInput(named name: String) throws -> HostInput {
    guard let input = hostInputNames[name] else {
        throw KeyMapError(errorDescription: "There is no key named \"\(name)\". "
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
let hostInputNames: [String: HostInput] = {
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
        "home": 115, "end": 119, "pageup": 116, "pagedown": 121, "forwarddelete": 117,
        "f1": 122, "f2": 120, "f3": 99, "f4": 118, "f5": 96, "f6": 97,
        "f7": 98, "f8": 100, "f9": 101, "f10": 109, "f11": 103, "f12": 111,
    ]
    var names = keys.mapValues { HostInput.key($0) }
    names["leftmouse"] = .mouse(.left)
    names["rightmouse"] = .mouse(.right)
    names["middlemouse"] = .mouse(.middle)
    return names
}()
