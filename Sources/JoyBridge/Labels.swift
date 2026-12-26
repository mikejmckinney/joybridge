import JoyConKit

extension Side {
    var name: String { self == .left ? "Left Joy-Con" : "Right Joy-Con" }
    /// The stick press, named as in the key map.
    var stick: String { self == .left ? "leftStick" : "rightStick" }
}

extension OutputKind {
    var label: String {
        switch self {
        case .keyboard: "Keyboard & Mouse"
        case .gamepad: "Gamepad"
        case .twoGamepads: "Two Gamepads"
        }
    }
}

/// The name printed on or used for a button, without its side.
func buttonLabel(_ name: String) -> String {
    switch name {
    case "leftStick", "rightStick": "Stick press"
    case "leftSL", "rightSL": "SL"
    case "leftSR", "rightSR": "SR"
    case "up", "down", "left", "right", "plus", "minus", "home", "capture": name.capitalized
    default: name.uppercased()
    }
}

/// The same with the side, where a button has a twin on the other Joy-Con.
func fullButtonLabel(_ name: String) -> String {
    switch name {
    case "leftStick": "Left stick press"
    case "rightStick": "Right stick press"
    case "leftSL", "leftSR": "Left \(buttonLabel(name))"
    case "rightSL", "rightSR": "Right \(buttonLabel(name))"
    default: buttonLabel(name)
    }
}

/// For something that does nothing.
let noAction = "None"

/// What a button does, as written on a key.
func actionLabel(_ keys: String?) -> String {
    guard let keys, let key = KeyMap.parts(of: keys).last else { return noAction }
    let held = KeyMap.parts(of: keys).dropLast()
    guard !held.isEmpty else { return keyLabel(key) }
    return held.map(modifierSymbol).joined() + (KeyMap.modifiers.contains(key) ? modifierSymbol(key) : keyLabel(key))
}

private func keyLabel(_ name: String) -> String {
    switch name {
    case "leftmouse": MouseButton.left.label
    case "rightmouse": MouseButton.right.label
    case "middlemouse": MouseButton.middle.label
    case "up": "↑"
    case "down": "↓"
    case "left": "←"
    case "right": "→"
    case "pageup": "Page up"
    case "pagedown": "Page down"
    case "forwarddelete": "Fwd delete"
    case "rightshift": "Right shift"
    case "rightcommand", "rightoption", "rightcontrol": "Right \(modifierSymbol(name))"
    default: name.prefix(1).uppercased() + name.dropFirst()
    }
}

func modifierSymbol(_ name: String) -> String {
    switch name {
    case "control", "rightcontrol": "⌃"
    case "option", "rightoption": "⌥"
    case "shift", "rightshift": "⇧"
    case "command", "rightcommand": "⌘"
    default: keyLabel(name) + " "
    }
}

extension KeyMap.Slot {
    var label: String {
        switch self {
        case .button(let name): fullButtonLabel(name)
        case .stick(let side, let direction): "\(side == .left ? "Left" : "Right") stick \(direction)"
        }
    }
}

/// What a stick does, short enough for a label.
func stickLabel(_ stick: KeyMap.Stick) -> String {
    if stick.mouse == true { return "Pointer" }
    let keys = [stick.up, stick.left, stick.down, stick.right]
    if keys == ["up", "left", "down", "right"] { return "Arrows" }
    if keys.allSatisfy({ $0 == nil }) { return noAction }
    return keys.map { $0 == nil ? "–" : actionLabel($0) }.joined(separator: " ")
}

extension MouseButton {
    var label: String {
        switch self {
        case .left: "Left click"
        case .right: "Right click"
        case .middle: "Middle click"
        }
    }
}
