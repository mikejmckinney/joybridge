import Foundation

/// Earlier versions of the profiles, for Undo.
public struct History {
    private static let longest = 100
    /// Dragging a slider changes one thing many times in a row. That is one step.
    private static let pause: TimeInterval = 1

    private var steps: [(name: String, before: ProfileList)] = []
    private var changedAt = -TimeInterval.infinity

    public init() {}

    /// What the next undo takes back.
    public var last: String? { steps.last?.name }

    /// - Parameter before: the profiles without the change.
    public mutating func add(_ name: String, before: ProfileList, now: TimeInterval) {
        defer { changedAt = now }
        if name == last, now - changedAt < Self.pause { return }
        steps.append((name, before))
        if steps.count > Self.longest { steps.removeFirst() }
    }

    public mutating func undo() -> ProfileList? {
        changedAt = -.infinity
        return steps.popLast()?.before
    }
}
