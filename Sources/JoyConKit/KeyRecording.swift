/// Turns what is typed into the name of a key or combination.
public struct KeyRecording {
    /// Modifiers pressed since none was held, in case no other key follows.
    private var modifiers: [String] = []
    /// Another key was pressed with them, so they don't count by themselves.
    private var hadKey = false

    public init() {}

    /// - Returns: the finished name, or nil for a key that JoyBridge can't press.
    public mutating func press(_ code: UInt16, held: Set<String>) -> String? {
        hadKey = !held.isEmpty
        return KeyMap.name(ofKey: code).map { KeyMap.combination(held, with: $0) }
    }

    /// Modifiers count by themselves once all of them are let go.
    /// - Returns: the finished name, or nil while it may still go on.
    public mutating func changeModifier(_ code: UInt16, held: Set<String>) -> String? {
        guard held.isEmpty else {
            if let name = KeyMap.name(ofKey: code), !modifiers.contains(name) { modifiers.append(name) }
            return nil
        }
        defer {
            modifiers = []
            hadKey = false
        }
        return modifiers.isEmpty || hadKey ? nil : modifiers.joined(separator: "+")
    }
}
