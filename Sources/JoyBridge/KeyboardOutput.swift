import AppKit
import JoyConKit

protocol Output: AnyObject {
    func update(_ state: GamepadState)
    /// Lets go of everything. The output isn't used again.
    func stop()
}

/// Turns the Joy-Cons into key presses and pointer movement.
final class KeyboardOutput: Output {
    private static let pointerInterval = 1.0 / 120
    /// A longer stall moves the pointer no further than this, so it can't leap.
    private static let longestStep = 0.1
    /// How long the timer outlives the last movement. A mouse moves in short
    /// bursts, and picking up the pointer's position again each time loses some.
    private static let idleLimit = 0.25
    private static let modifierDelay = 0.1

    private let source = CGEventSource(stateID: .hidSystemState)
    private var mapper: InputMapper
    private var clicks = ClickCounter()
    private var clickCounts: [MouseButton: Int] = [:]
    private var pointerTimer: Timer?
    private var pointerMovedAt: TimeInterval = 0
    private var pointerActiveAt: TimeInterval = 0
    /// Where the pointer is during a stick movement. macOS reports a position
    /// late, so reading it back between events would lose some of them.
    private var pointer = CGPoint.zero
    private var heldMouseButtons: [MouseButton] = []
    private var heldModifiers: Set<UInt16> = []
    /// When each modifier was last let go, by key code.
    private var modifiersReleasedAt: [UInt16: TimeInterval] = [:]

    init(_ map: KeyMap, mouseMode: Bool = false, gyroAiming: Bool = false) throws {
        mapper = try InputMapper(map, mouseMode: mouseMode, gyroAiming: gyroAiming)
    }

    func update(_ state: GamepadState) {
        mapper.update(state).forEach(post)
        if mapper.isPointerActive, pointerTimer == nil { startPointerTimer() }
    }

    /// Switches to other settings without letting go of anything.
    func use(_ map: KeyMap, mouseMode: Bool, gyroAiming: Bool) throws {
        try mapper.use(map, mouseMode: mouseMode, gyroAiming: gyroAiming)
    }

    func stop() {
        mapper.releaseAll().forEach(post)
        stopPointerTimer()
    }

    private func post(_ change: HostInputChange) {
        switch change.input {
        case .key(let code):
            let event = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: change.isDown)
            if change.input.isModifier {
                if change.isDown {
                    heldModifiers.insert(code)
                } else {
                    heldModifiers.remove(code)
                    modifiersReleasedAt[code] = ProcessInfo.processInfo.systemUptime
                }
            }
            setModifiers(of: event)
            event?.post(tap: .cghidEventTap)
        case .mouse(let button):
            heldMouseButtons.removeAll { $0 == button }
            if change.isDown { heldMouseButtons.append(button) }
            let location = pointerTimer == nil ? Self.reportedPointer : pointer
            if change.isDown {
                clickCounts[button] = clicks.press(
                    button, at: SIMD2(Float(location.x), Float(location.y)),
                    time: ProcessInfo.processInfo.systemUptime, interval: NSEvent.doubleClickInterval
                )
            }
            postMouse(change.isDown ? button.downEvent : button.upEvent, button: button, at: location)
        }
    }

    /// macOS gives a new event the modifiers it knows of, and it learns about
    /// posted ones a moment later. This corrects the ones JoyBridge changed and
    /// leaves those held on a keyboard.
    private func setModifiers(of event: CGEvent?) {
        let now = ProcessInfo.processInfo.systemUptime
        for (code, time) in modifiersReleasedAt where now - time < Self.modifierDelay {
            event?.flags.subtract(CGEventFlags(modifier: code))
        }
        for code in heldModifiers { event?.flags.formUnion(CGEventFlags(modifier: code)) }
    }

    private func startPointerTimer() {
        let timer = Timer(timeInterval: Self.pointerInterval, repeats: true) { [weak self] _ in self?.movePointer() }
        // Common modes let the pointer move through an open menu.
        RunLoop.main.add(timer, forMode: .common)
        pointerTimer = timer
        pointerMovedAt = ProcessInfo.processInfo.systemUptime
        pointerActiveAt = pointerMovedAt
        pointer = Self.reportedPointer
    }

    private func stopPointerTimer() {
        pointerTimer?.invalidate()
        pointerTimer = nil
    }

    private func movePointer() {
        // Timers fire late on a busy Mac, so the distance follows the clock.
        let now = ProcessInfo.processInfo.systemUptime
        let step = mapper.advance(by: min(now - pointerMovedAt, Self.longestStep))
        pointerMovedAt = now
        if mapper.isPointerActive {
            pointerActiveAt = now
        } else if now - pointerActiveAt >= Self.idleLimit {
            stopPointerTimer()
        }
        if step.scroll != .zero { scroll(step.scroll) }
        if step.move != .zero { move(step.move) }
    }

    private func scroll(_ distance: SIMD2<Float>) {
        CGEvent(
            scrollWheelEvent2Source: source, units: .pixel, wheelCount: 2,
            wheel1: Int32(distance.y), wheel2: Int32(-distance.x), wheel3: 0
        )?.post(tap: .cghidEventTap)
    }

    private func move(_ step: SIMD2<Float>) {
        let delta = CGVector(dx: Double(step.x), dy: Double(step.y))
        let from = pointer
        var to = CGPoint(x: from.x + delta.dx, y: from.y + delta.dy)
        // Posting a point outside every display would lose the pointer.
        if !Self.isOnScreen(to) {
            to = [CGPoint(x: to.x, y: from.y), CGPoint(x: from.x, y: to.y)].first(where: Self.isOnScreen) ?? from
        }
        pointer = to
        let button = heldMouseButtons.last
        // Games that capture the pointer read the deltas, not the position.
        postMouse(button?.dragEvent ?? .mouseMoved, button: button ?? .left, at: to, delta: delta)
    }

    private static var reportedPointer: CGPoint {
        CGEvent(source: nil)?.location ?? .zero
    }

    private func postMouse(_ type: CGEventType, button: MouseButton, at point: CGPoint, delta: CGVector = .zero) {
        let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: button.cgButton)
        setModifiers(of: event)
        event?.setIntegerValueField(.mouseEventDeltaX, value: Int64(delta.dx))
        event?.setIntegerValueField(.mouseEventDeltaY, value: Int64(delta.dy))
        if type != .mouseMoved {
            event?.setIntegerValueField(.mouseEventClickState, value: Int64(clickCounts[button] ?? 1))
        }
        event?.post(tap: .cghidEventTap)
    }

    private static func isOnScreen(_ point: CGPoint) -> Bool {
        var count: UInt32 = 0
        CGGetDisplaysWithPoint(point, 0, nil, &count)
        return count > 0
    }
}

private extension CGEventFlags {
    /// - Parameter modifier: a key code from Carbon's `HIToolbox/Events.h`.
    init(modifier: UInt16) {
        self = switch modifier {
        case 54, 55: .maskCommand
        case 56, 60: .maskShift
        case 58, 61: .maskAlternate
        case 59, 62: .maskControl
        default: []
        }
    }
}

private extension MouseButton {
    var cgButton: CGMouseButton {
        switch self {
        case .left: .left
        case .right: .right
        case .middle: .center
        }
    }

    var downEvent: CGEventType {
        switch self {
        case .left: .leftMouseDown
        case .right: .rightMouseDown
        case .middle: .otherMouseDown
        }
    }

    var upEvent: CGEventType {
        switch self {
        case .left: .leftMouseUp
        case .right: .rightMouseUp
        case .middle: .otherMouseUp
        }
    }

    var dragEvent: CGEventType {
        switch self {
        case .left: .leftMouseDragged
        case .right: .rightMouseDragged
        case .middle: .otherMouseDragged
        }
    }
}
