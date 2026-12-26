extension KeyMap {
    /// Something that presses keys: a button, or a stick pushed one way.
    public enum Slot: Hashable, Sendable {
        case button(String)
        case stick(Side, Direction)
    }

    public enum Direction: CaseIterable, Sendable {
        case up, left, down, right

        fileprivate var path: WritableKeyPath<Stick, String?> {
            switch self {
            case .up: \.up
            case .left: \.left
            case .down: \.down
            case .right: \.right
            }
        }
    }

    public subscript(stick side: Side) -> Stick {
        get { side == .left ? leftStick : rightStick }
        set { if side == .left { leftStick = newValue } else { rightStick = newValue } }
    }

    public subscript(slot: Slot) -> String? {
        get {
            switch slot {
            case .button(let name): buttons[name]
            case .stick(let side, let direction): self[stick: side][keyPath: direction.path]
            }
        }
        set {
            switch slot {
            case .button(let name): buttons[name] = newValue
            case .stick(let side, let direction): self[stick: side][keyPath: direction.path] = newValue
            }
        }
    }

    /// Everything else that presses the same, in the order of the Joy-Cons.
    public func slots(pressing keys: String, besides slot: Slot) -> [Slot] {
        let wanted = Set(Self.parts(of: keys))
        let all: [Slot] = Side.allCases.flatMap { side in
            Self.buttons(on: side).map(Slot.button)
                // A stick that moves the pointer presses none of its keys.
                + (self[stick: side].mouse == true ? [] : Direction.allCases.map { Slot.stick(side, $0) })
        }
        return all.filter { $0 != slot && self[$0].map { Set(Self.parts(of: $0)) } == wanted }
    }

    // MARK: Combinations

    /// In the order in which macOS writes them.
    public static let modifiers = ["control", "option", "shift", "command"]

    /// The keys of a combination such as "shift+command+4".
    public static func parts(of keys: String) -> [String] {
        keys.split(separator: "+").map(String.init)
    }

    /// Joins held keys and the one pressed last. The order of the held ones
    /// doesn't matter.
    public static func combination(_ held: Set<String>, with key: String) -> String {
        (modifiers.filter { held.contains($0) && $0 != key } + [key]).joined(separator: "+")
    }

    /// The name of a key code from a keyboard, or nil for one that JoyBridge
    /// can't press.
    public static func name(ofKey code: UInt16) -> String? {
        hostInputNames.first { $0.value == .key(code) }?.key
    }
}

extension HostInput {
    /// Whether it changes what other keys do.
    public var isModifier: Bool {
        if case .key(let code) = self { (54...62).contains(code) && code != 57 } else { false }
    }
}
