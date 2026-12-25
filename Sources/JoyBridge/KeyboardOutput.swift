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

    private let source = CGEventSource(stateID: .hidSystemState)
    private var mapper: InputMapper
    private var state = GamepadState()
    private var pointerTimer: Timer?
    /// Movement too small to post yet. Events carry whole points only.
    private var pointerRemainder = SIMD2<Float>.zero
    private var heldMouseButtons: [MouseButton] = []

    init(_ map: KeyMap) throws {
        mapper = try InputMapper(map)
    }

    /// macOS drops the events this class posts until the user allows them.
    static func isAllowed(askingUser ask: Bool) -> Bool {
        AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue(): ask] as CFDictionary)
    }

    func update(_ state: GamepadState) {
        self.state = state
        mapper.update(state).forEach(post)
        updatePointerTimer()
    }

    func stop() {
        state = GamepadState()
        mapper.releaseAll().forEach(post)
        updatePointerTimer()
    }

    private func post(_ change: HostInputChange) {
        switch change.input {
        case .key(let code):
            CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: change.isDown)?.post(tap: .cghidEventTap)
        case .mouse(let button):
            heldMouseButtons.removeAll { $0 == button }
            if change.isDown { heldMouseButtons.append(button) }
            postMouse(change.isDown ? button.downEvent : button.upEvent, button: button, at: pointerLocation)
        }
    }

    private func updatePointerTimer() {
        if mapper.pointerVelocity(state) == .zero {
            pointerTimer?.invalidate()
            pointerTimer = nil
            pointerRemainder = .zero
        } else if pointerTimer == nil {
            let timer = Timer(timeInterval: Self.pointerInterval, repeats: true) { [weak self] _ in self?.movePointer() }
            // Common modes let the stick move through an open menu.
            RunLoop.main.add(timer, forMode: .common)
            pointerTimer = timer
        }
    }

    private func movePointer() {
        pointerRemainder += mapper.pointerVelocity(state) * Float(Self.pointerInterval)
        let step = pointerRemainder.rounded(.towardZero)
        guard step != .zero else { return }
        pointerRemainder -= step
        let delta = CGVector(dx: Double(step.x), dy: Double(step.y))
        let from = pointerLocation
        var to = CGPoint(x: from.x + delta.dx, y: from.y + delta.dy)
        // Posting a point outside every display would lose the pointer.
        if !Self.isOnScreen(to) {
            to = [CGPoint(x: to.x, y: from.y), CGPoint(x: from.x, y: to.y)].first(where: Self.isOnScreen) ?? from
        }
        let button = heldMouseButtons.last
        // Games that capture the pointer read the deltas, not the position.
        postMouse(button?.dragEvent ?? .mouseMoved, button: button ?? .left, at: to, delta: delta)
    }

    private var pointerLocation: CGPoint {
        CGEvent(source: nil)?.location ?? .zero
    }

    private func postMouse(_ type: CGEventType, button: MouseButton, at point: CGPoint, delta: CGVector = .zero) {
        let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: button.cgButton)
        event?.setIntegerValueField(.mouseEventDeltaX, value: Int64(delta.dx))
        event?.setIntegerValueField(.mouseEventDeltaY, value: Int64(delta.dy))
        event?.post(tap: .cghidEventTap)
    }

    private static func isOnScreen(_ point: CGPoint) -> Bool {
        var count: UInt32 = 0
        CGGetDisplaysWithPoint(point, 0, nil, &count)
        return count > 0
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
