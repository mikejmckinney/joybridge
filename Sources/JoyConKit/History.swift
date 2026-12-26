import Foundation

/// Earlier versions of the profiles, for Undo.
public struct History {
    private struct Step {
        let name: String
        let before: ProfileList
        /// The slider that made it, if one did.
        let slider: AnyHashable?
    }

    private static let longest = 100
    /// Dragging a slider changes one thing many times in a row. That is one step.
    private static let pause: TimeInterval = 1

    private var steps: [Step] = []
    private var changedAt = -TimeInterval.infinity

    public init() {}

    /// What the next undo takes back, and in which profile.
    public var last: (name: String, profile: String)? {
        steps.last.map { ($0.name, $0.before.active.name) }
    }

    /// - Parameters:
    ///   - before: the profiles without the change.
    ///   - slider: tells the slider that made the change from others.
    public mutating func add(_ name: String, before: ProfileList, slider: AnyHashable? = nil, now: TimeInterval) {
        defer { changedAt = now }
        if let slider, let last = steps.last, last.slider == slider, last.before.active.name == before.active.name,
           now - changedAt < Self.pause { return }
        steps.append(Step(name: name, before: before, slider: slider))
        if steps.count > Self.longest { steps.removeFirst() }
    }

    /// - Returns: the profiles without the last change. The one in use stays in
    ///   use, unless the change added, removed or renamed a profile.
    public mutating func undo(_ now: ProfileList) -> ProfileList? {
        changedAt = -.infinity
        guard var before = steps.popLast()?.before else { return nil }
        if before.names == now.names { before.choose(now.active.name) }
        return before
    }
}
