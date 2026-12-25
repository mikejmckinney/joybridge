import CoreGraphics
import XCTest
@testable import JoyBridge
@testable import JoyConKit

private func state(_ buttons: Buttons = [], left: SIMD2<Float> = .zero, right: SIMD2<Float> = .zero) -> GamepadState {
    var state = GamepadState()
    state.apply(JoyConInput(buttons: buttons.intersection(.on(.left)), stick: left, batteryVolts: 4), from: .left)
    state.apply(JoyConInput(buttons: buttons.intersection(.on(.right)), stick: right, batteryVolts: 4), from: .right)
    return state
}

final class GamepadStateTests: XCTestCase {
    func testEveryButtonBelongsToOneSide() {
        XCTAssertTrue(Buttons.on(.left).isDisjoint(with: .on(.right)))
    }

    func testDisconnectReleasesOnlyThatSide() {
        var both = state([.a, .up], left: SIMD2(1, 0), right: SIMD2(0, 1))
        both.clear(.left)
        XCTAssertEqual(both, state([.a], right: SIMD2(0, 1)))
    }
}

final class InputMapperTests: XCTestCase {
    private let w = HostInput.key(13)

    func testPressAndReleaseAreReportedOnce() throws {
        var mapper = try InputMapper(.standard)
        let space = HostInput.key(49)
        XCTAssertEqual(mapper.update(state(.b)), [HostInputChange(input: space, isDown: true)])
        XCTAssertEqual(mapper.update(state(.b)), [])
        XCTAssertEqual(mapper.update(state()), [HostInputChange(input: space, isDown: false)])
    }

    func testStickNearTheEdgeDoesNotChatter() throws {
        var mapper = try InputMapper(.standard)
        XCTAssertEqual(mapper.update(state(left: SIMD2(0, 0.35))), [])
        XCTAssertEqual(mapper.update(state(left: SIMD2(0, 0.45))), [HostInputChange(input: w, isDown: true)])
        XCTAssertEqual(mapper.update(state(left: SIMD2(0, 0.35))), [])
        XCTAssertEqual(mapper.update(state(left: SIMD2(0, 0.25))), [HostInputChange(input: w, isDown: false)])
    }

    func testPointerFollowsTheStickInScreenCoordinates() throws {
        let mapper = try InputMapper(.standard)
        XCTAssertEqual(mapper.pointerVelocity(state(right: SIMD2(0, 1))), SIMD2(0, -1200))
        XCTAssertEqual(mapper.pointerVelocity(state(right: SIMD2(0.1, 0))), .zero, "inside the dead zone")
        XCTAssertEqual(mapper.pointerVelocity(state(left: SIMD2(1, 0))), .zero, "the left stick presses keys")
    }

    func testKeyMapSurvivesTheFile() throws {
        XCTAssertEqual(try KeyMap.load(from: KeyMap.standard.json()), .standard)
    }

    func testMistakesNameTheCulprit() {
        var map = KeyMap.standard
        map.buttons["zz"] = "space"
        assertError(contains: "\"zz\"") { try InputMapper(map) }
        map = .standard
        map.buttons["a"] = "spacebar"
        assertError(contains: "\"spacebar\"") { try InputMapper(map) }
        assertError(contains: "leftStick") {
            try KeyMap.load(from: Data(#"{"buttons": {}, "rightStick": {}, "mouseSpeed": 1}"#.utf8))
        }
        assertError(contains: "rightStick: there is no setting named \"mouze\"") {
            try KeyMap.load(from: Data(
                #"{"buttons": {}, "leftStick": {}, "rightStick": {"mouze": true}, "mouseSpeed": 1}"#.utf8
            ))
        }
    }

    private func assertError<T>(contains text: String, _ body: () throws -> T) {
        XCTAssertThrowsError(try body()) { error in
            XCTAssertTrue(error.localizedDescription.contains(text), error.localizedDescription)
        }
    }
}

/// Runs reports through the gate and the key map, the way the app does.
final class InputGateTests: XCTestCase {
    private let mine = UUID()
    private let stranger = UUID()
    private var gate = InputGate()
    private var mapper: InputMapper!
    private var current = GamepadState()

    private let click = HostInput.mouse(.left)
    private let w = HostInput.key(13)

    override func setUpWithError() throws {
        gate = InputGate(approved: [mine])
        mapper = try InputMapper(.standard)
        current = GamepadState()
    }

    private func report(
        _ buttons: Buttons = [], stick: SIMD2<Float> = .zero, from joyCon: UUID, _ side: Side, at now: TimeInterval
    ) -> [HostInputChange] {
        let input = JoyConInput(buttons: buttons, stick: stick, batteryVolts: 4)
        return pass(gate.receive(input, from: joyCon, side: side, now: now))
    }

    private func pass(_ state: GamepadState?) -> [HostInputChange] {
        guard let state else { return [] }
        current = state
        return mapper.update(state)
    }

    func testUnknownJoyConDoesNothingUntilApproved() {
        XCTAssertEqual(report(.zr, stick: SIMD2(1, 0), from: stranger, .right, at: 0), [])
        XCTAssertEqual(mapper.pointerVelocity(current), .zero)

        gate.approve(stranger)
        XCTAssertEqual(report(.zr, from: stranger, .right, at: 0.1), [HostInputChange(input: click, isDown: true)])
    }

    func testUnknownJoyConCannotTakeAFreedSide() {
        XCTAssertEqual(report(.zr, from: mine, .right, at: 0), [HostInputChange(input: click, isDown: true)])
        XCTAssertEqual(pass(gate.disconnect(.right)), [HostInputChange(input: click, isDown: false)])
        XCTAssertEqual(report(.zr, stick: SIMD2(1, 0), from: stranger, .right, at: 1), [])
        XCTAssertEqual(mapper.pointerVelocity(current), .zero)
    }

    func testForgettingAppliesToTheNextReport() {
        gate.forgetAll()
        XCTAssertEqual(report(.zr, from: mine, .right, at: 0), [])
    }

    func testSilentSideLetsGoWhileTheOtherKeepsWorking() {
        let left = UUID()
        gate.approve(left)
        XCTAssertEqual(
            report(.zr, stick: SIMD2(1, 0), from: mine, .right, at: 0), [HostInputChange(input: click, isDown: true)]
        )
        XCTAssertGreaterThan(mapper.pointerVelocity(current).x, 0)

        // The right one goes quiet. The left one pushes its stick up at 0.1 s.
        var changes: [HostInputChange] = []
        for step in 1...20 {
            let now = Double(step) / 10
            changes += report(stick: SIMD2(0, 1), from: left, .left, at: now)
            changes += pass(gate.releaseSilent(now: now))
        }
        XCTAssertEqual(changes, [HostInputChange(input: w, isDown: true), HostInputChange(input: click, isDown: false)])
        XCTAssertEqual(mapper.pointerVelocity(current), .zero)
    }

    func testSteadyReportsAreNotSilence() {
        for step in 0..<20 {
            let now = Double(step) / 10
            _ = report(.zr, from: mine, .right, at: now)
            XCTAssertNil(gate.releaseSilent(now: now + 0.05))
        }
    }
}

final class XboxReportTests: XCTestCase {
    func testLayout() {
        XCTAssertEqual([UInt8](XboxReport.encode(state())), bytes("01 ff7fff7fff7fff7f 0000 0000 00 00 00 00"))
        let busy = state([.b, .zl, .up, .right, .plus, .capture], left: SIMD2(-1, 1), right: SIMD2(1, -1))
        XCTAssertEqual([UInt8](XboxReport.encode(busy)), bytes("01 00000000ffffffff ff03 0000 02 01 08 01"))
    }

    /// The descriptor tells macOS how long a report is, so the two must agree.
    func testDescriptorDescribesTheReport() {
        let descriptor = [UInt8](XboxReport.descriptor)
        var index = 0, size = 0, count = 0, inputBits = 0, outputBits = 0, depth = 0
        while index < descriptor.count {
            let prefix = descriptor[index]
            let length = [0, 1, 2, 4][Int(prefix & 3)]
            let value = descriptor[(index + 1)..<(index + 1 + length)].reversed().reduce(0) { $0 << 8 | Int($1) }
            switch prefix & 0xFC {
            case 0x74: size = value
            case 0x94: count = value
            case 0x80: inputBits += size * count
            case 0x90: outputBits += size * count
            case 0xA0: depth += 1
            case 0xC0: depth -= 1
            default: break
            }
            index += 1 + length
        }
        XCTAssertEqual(depth, 0)
        XCTAssertEqual(inputBits / 8 + 1, XboxReport.encode(state()).count)
        XCTAssertEqual(outputBits / 8 + 1, Self.rumbleReport.count)
    }

    /// SDL's request for a strong heavy motor and a half-strength light one.
    private static let rumbleReport = bytes("03 0f 00 00 64 32 ff 00 eb")

    func testRumbleRequest() throws {
        let request = try XCTUnwrap(XboxReport.decodeRumble(Data(Self.rumbleReport)))
        XCTAssertEqual(request.rumble, Rumble(low: 1, high: 0.5))
        XCTAssertEqual(request.duration, 601.8, accuracy: 0.001)
        let lightOnly = try XCTUnwrap(XboxReport.decodeRumble(Data(bytes("03 01 00 00 64 32 0a 00 00"))))
        XCTAssertEqual(lightOnly.rumble, Rumble(low: 0, high: 0.5), "motors outside the mask stay still")
        XCTAssertEqual(lightOnly.duration, 0.1, accuracy: 0.001)
        XCTAssertNil(XboxReport.decodeRumble(XboxReport.encode(state())))
    }
}

final class RumbleTests: XCTestCase {
    /// The silent packet a Switch 2 sends a right Joy-Con 2, from the same
    /// recording as `FakeJoyCon`.
    func testPacketLayoutMatchesTheConsole() {
        let silent = Rumble.packet(counter: 0, first: (0x181, 0), second: (0x1E1, 0))
        XCTAssertEqual(silent, bytes("00 50 8101101e00") + [UInt8](repeating: 0, count: 35))
    }

    /// The same request through SDL's `EncodeHDRumble` gives these five bytes.
    func testFullStrengthMatchesSDL() {
        XCTAssertEqual(Array(Rumble.full.packet(counter: 18)[1...6]), bytes("52 8715275171"))
    }

    func testRumbleEndsWithSilence() {
        var player = RumblePlayer()
        XCTAssertNil(player.nextPacket(now: 0))
        player.play(.full, for: 0.02, now: 0)
        XCTAssertEqual(player.nextPacket(now: 0), Rumble.full.packet(counter: 0))
        XCTAssertEqual(player.nextPacket(now: 0.015), Rumble.full.packet(counter: 1))
        XCTAssertEqual(player.nextPacket(now: 0.03), Rumble.off.packet(counter: 2))
        XCTAssertNil(player.nextPacket(now: 0.045))
    }

    func testStoppingEarlySendsSilence() {
        var player = RumblePlayer()
        player.play(.full, for: 10, now: 0)
        _ = player.nextPacket(now: 0)
        player.play(.off, for: 0, now: 1)
        XCTAssertEqual(player.nextPacket(now: 1), Rumble.off.packet(counter: 1))
        XCTAssertNil(player.nextPacket(now: 1.015))
    }
}

/// Presses real keys on this Mac and reads them back from macOS.
final class KeyboardOutputTests: XCTestCase {
    private var output: KeyboardOutput!

    override func setUpWithError() throws {
        try XCTSkipUnless(KeyboardOutput.isAllowed(askingUser: false), "needs the Accessibility permission")
        output = try KeyboardOutput(.standard)
    }

    override func tearDown() { output?.stop() }

    func testJoyConReportHoldsARealKey() throws {
        let session = JoyConSession(side: .left)
        let joyCon = FakeJoyCon(session)
        session.start()
        var gamepad = GamepadState()

        // Left stick pushed all the way up.
        gamepad.apply(try XCTUnwrap(session.receiveInput(report(left: "1448cc"))), from: .left)
        output.update(gamepad)
        XCTAssertTrue(waitUntil(key: 13, isDown: true), "W should be down")

        gamepad.clear(.left)
        output.update(gamepad)
        XCTAssertTrue(waitUntil(key: 13, isDown: false), "W should be up after a disconnect")
        _ = joyCon
    }

    func testStopLetsGo() {
        output.update(state(.leftStick))
        XCTAssertTrue(waitUntil(key: 56, isDown: true), "Shift should be down")
        output.stop()
        XCTAssertTrue(waitUntil(key: 56, isDown: false), "Shift should be up")
    }

    func testRightStickMovesThePointer() throws {
        let start = try XCTUnwrap(CGEvent(source: nil)).location
        output.update(state(right: SIMD2(start.x > 400 ? -1 : 1, 0)))
        RunLoop.main.run(until: Date().addingTimeInterval(0.25))
        output.update(state())
        let end = try XCTUnwrap(CGEvent(source: nil)).location
        XCTAssertGreaterThan(abs(end.x - start.x), 150)
        XCTAssertEqual(end.y, start.y, accuracy: 1)
    }

    /// A third of full tilt moves less than half a point per event.
    func testSlowTiltStillMovesThePointer() throws {
        let start = try XCTUnwrap(CGEvent(source: nil)).location
        output.update(state(right: SIMD2(start.x > 400 ? -0.3 : 0.3, 0)))
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        output.update(state())
        let end = try XCTUnwrap(CGEvent(source: nil)).location
        XCTAssertEqual(abs(end.x - start.x), 25, accuracy: 10)
    }

    private func waitUntil(key: CGKeyCode, isDown: Bool) -> Bool {
        let deadline = Date().addingTimeInterval(2)
        while Date() < deadline {
            if CGEventSource.keyState(.combinedSessionState, key: key) == isDown { return true }
            usleep(10_000)
        }
        return false
    }
}
