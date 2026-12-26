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
        XCTAssertEqual(both.buttons, .a)
        XCTAssertEqual(both.leftStick, .zero)
        XCTAssertEqual(both.rightStick, SIMD2(0, 1))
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
        var mapper = try InputMapper(.standard)
        _ = mapper.update(state(right: SIMD2(0, 1)))
        XCTAssertEqual(mapper.advance(by: 0.5).move, SIMD2(0, -600))
        _ = mapper.update(state(right: SIMD2(0.1, 0)))
        XCTAssertFalse(mapper.isPointerActive, "inside the dead zone")
        _ = mapper.update(state(left: SIMD2(1, 0)))
        XCTAssertFalse(mapper.isPointerActive, "the left stick presses keys")
    }

    func testKeyMapSurvivesTheFile() throws {
        let json = try KeyMap.standard.json()
        XCTAssertEqual(try KeyMap.load(from: json), .standard)
        XCTAssertTrue(String(decoding: json, as: UTF8.self).contains("\"sensorSpeed\" : 0.7"))
    }

    func testOlderKeyMapGetsTheNewSettings() throws {
        let map = try KeyMap.load(from: Data(
            #"{"buttons": {}, "leftStick": {}, "rightStick": {}, "mouseSpeed": 1}"#.utf8
        ))
        XCTAssertEqual(map.gyroButton, "zl")
        XCTAssertEqual(map.sensorSpeed, KeyMap.standard.sensorSpeed)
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

/// A right Joy-Con lying on its side on a desk.
private func onDesk(
    _ buttons: Buttons = [], stick: SIMD2<Float> = .zero, x: UInt16 = 0, y: UInt16 = 0, distance: UInt16 = 20
) -> GamepadState {
    var state = GamepadState()
    let mouse = MouseSample(x: x, y: y, distance: distance)
    state.apply(JoyConInput(buttons: buttons, stick: stick, batteryVolts: 4, mouse: mouse), from: .right)
    return state
}

final class KeyMapListTests: XCTestCase {
    /// The settings window offers these lists, so a name the app doesn't know
    /// would break the user's key map.
    func testEveryOfferedNameWorks() throws {
        var map = KeyMap.standard
        for button in KeyMap.buttons(on: .left) + KeyMap.buttons(on: .right) {
            map.buttons = [button: "a"]
            map.gyroButton = button
            XCTAssertNoThrow(try InputMapper(map), button)
        }
        for key in KeyMap.keyGroups.joined() {
            map.buttons = ["a": key]
            XCTAssertNoThrow(try InputMapper(map), key)
        }
        XCTAssertEqual(KeyMap.buttons(on: .left).count + KeyMap.buttons(on: .right).count, 23)
        XCTAssertEqual(KeyMap.keyGroups.joined().count, Set(KeyMap.keyGroups.joined()).count)
        XCTAssertEqual(KeyMap.keyGroups.joined().count, 84, "every key the app knows")
    }
}

final class SidewaysTests: XCTestCase {
    private func held(_ side: Side, _ buttons: Buttons = [], stick: SIMD2<Float> = .zero) -> GamepadState {
        var state = GamepadState()
        state.apply(JoyConInput(buttons: buttons, stick: stick, batteryVolts: 4), from: side)
        return state.sideways(side)
    }

    func testTheStickTurnsWithTheJoyCon() {
        let up = SIMD2<Float>(0, 1), left = SIMD2<Float>(-1, 0)
        // SL and SR are on the right edge of the left Joy-Con and on the left edge of the right one.
        XCTAssertEqual(held(.left, stick: SIMD2(1, 0)).leftStick, up)
        XCTAssertEqual(held(.right, stick: SIMD2(-1, 0)).leftStick, up)
        // The left one lies with its top to the left, the right one with its top to the right.
        XCTAssertEqual(held(.left, stick: SIMD2(0, 1)).leftStick, left)
        XCTAssertEqual(held(.right, stick: SIMD2(0, -1)).leftStick, left)
        XCTAssertEqual(held(.right, stick: SIMD2(0.5, 0.5)).rightStick, .zero)
    }

    /// What a game sees, in the Xbox controller's names.
    func testEveryButtonGoesByItsPlaceInThatGrip() {
        let xbox: [(name: String, byte: Int, bits: UInt8)] = [
            ("A", 14, 0x01), ("B", 14, 0x02), ("X", 14, 0x08), ("Y", 14, 0x10), ("LB", 14, 0x40), ("RB", 14, 0x80),
            ("View", 15, 0x04), ("Menu", 15, 0x08), ("Xbox", 15, 0x10), ("LS", 15, 0x20),
            ("LT", 10, 0x03), ("RT", 12, 0x03),
        ]
        let expected: [(Side, [(Buttons, String)])] = [
            (.left, [
                (.left, "A"), (.down, "B"), (.up, "X"), (.right, "Y"), (.leftSL, "LB"), (.leftSR, "RB"),
                (.l, "LT"), (.zl, "RT"), (.leftStick, "LS"), (.minus, "Menu"), (.capture, "View"),
            ]),
            (.right, [
                (.a, "A"), (.x, "B"), (.b, "X"), (.y, "Y"), (.rightSL, "LB"), (.rightSR, "RB"),
                (.r, "LT"), (.zr, "RT"), (.rightStick, "LS"), (.plus, "Menu"), (.c, "View"), (.home, "Xbox"),
            ]),
        ]
        for (side, buttons) in expected {
            XCTAssertEqual(buttons.reduce(into: Buttons()) { $0.formUnion($1.0) }, .on(side), "every button is listed")
            for (button, name) in buttons {
                let report = [UInt8](XboxReport.encode(held(side, button), map: .sideways))
                let pressed = xbox.filter { report[$0.byte] & $0.bits != 0 }.map(\.name)
                XCTAssertEqual(pressed, [name], "\(side) \(button)")
                XCTAssertEqual(report[13], 0, "no d-pad")
            }
        }
    }

    func testEachPlayerHasOnlyTheirOwnJoyCon() {
        var state = GamepadState()
        state.apply(JoyConInput(buttons: .left, stick: .zero, batteryVolts: 4), from: .left)
        state.apply(JoyConInput(buttons: .zr, stick: SIMD2(0, 1), batteryVolts: 4), from: .right)
        XCTAssertEqual(state.sideways(.left).buttons, .left)
        XCTAssertEqual(state.sideways(.left).leftStick, .zero)
        XCTAssertEqual(state.sideways(.right).buttons, .zr)
        state.clear(.right)
        XCTAssertEqual(state.sideways(.right), GamepadState(), "a Joy-Con that left lets go of everything")
        XCTAssertEqual(state.sideways(.left).buttons, .left)
    }
}

final class JoyConReadingTests: XCTestCase {
    func testShowsWhatOneJoyConDoes() throws {
        var state = GamepadState()
        XCTAssertNil(state.reading(.left))
        state.apply(
            JoyConInput(
                buttons: [.zl, .leftSL], stick: SIMD2(-1, 0.5), batteryVolts: 4,
                mouse: MouseSample(x: 0, y: 0, distance: 90), rotation: SIMD3(3, 0, -4)
            ),
            from: .left
        )
        let left = try XCTUnwrap(state.reading(.left))
        XCTAssertEqual(state.pressed, ["zl", "leftSL"])
        XCTAssertEqual(left.stick, SIMD2(-1, 0.5))
        XCTAssertEqual(left.turning, 5)
        XCTAssertNil(state.reading(.right), "the other one isn't connected")
        XCTAssertEqual(state.surfaces(after: []), [.left])
        state.apply(
            JoyConInput(buttons: .a, stick: .zero, batteryVolts: 4, mouse: MouseSample(x: 0, y: 0, distance: 3000)),
            from: .right
        )
        XCTAssertEqual(state.pressed, ["zl", "leftSL", "a"])
        XCTAssertEqual(state.surfaces(after: [.left, .right]), [.left])
    }
}

final class KeyMapLimitTests: XCTestCase {
    private let numbers: [(name: String, path: WritableKeyPath<KeyMap, Float>, range: ClosedRange<Float>)] = [
        ("mouseSpeed", \.mouseSpeed, KeyMap.mouseSpeeds), ("scrollSpeed", \.scrollSpeed, KeyMap.scrollSpeeds),
        ("sensorSpeed", \.sensorSpeed, KeyMap.sensorSpeeds), ("gyroSpeed", \.gyroSpeed, KeyMap.gyroSpeeds),
        ("gyroStickSpeed", \.gyroStickSpeed, KeyMap.gyroStickSpeeds),
        ("gyroStickStart", \.gyroStickStart, KeyMap.gyroStickStarts),
        ("gyroStickFullTurn", \.gyroStickFullTurn, KeyMap.gyroStickFullTurns),
        ("gyroSmoothing", \.gyroSmoothing, KeyMap.gyroSmoothings),
        ("leftDeadZone", \.leftDeadZone, KeyMap.deadZones), ("rightDeadZone", \.rightDeadZone, KeyMap.deadZones),
        ("rumbleStrength", \.rumbleStrength, KeyMap.rumbleStrengths),
    ]

    func testNumbersOutsideTheirRangeArePulledIn() throws {
        XCTAssertEqual(KeyMap.standard.withinLimits(), .standard)
        for (name, path, range) in numbers {
            for (typed, kept) in [(1e12, range.upperBound), (-1e12, range.lowerBound)] as [(Float, Float)] {
                var map = KeyMap.standard
                map[keyPath: path] = typed
                XCTAssertEqual(map.withinLimits()[keyPath: path], kept, name)
                XCTAssertEqual(try KeyMap.load(from: map.json())[keyPath: path], kept, "\(name) from a file")
            }
            var map = KeyMap.standard
            map[keyPath: path] = .nan
            XCTAssertEqual(map.withinLimits(), .standard, name)
        }
    }

    func testNoSpeedCanOverflowAMove() throws {
        var map = KeyMap.standard
        map.scrollSpeed = 1e12
        map.mouseSpeed = 1e12
        var mapper = try InputMapper(map, mouseMode: true)
        _ = mapper.update(onDesk(stick: SIMD2(0, 1)))
        XCTAssertEqual(mapper.advance(by: 0.1).scroll.y, 30000)
        _ = mapper.update(onDesk(stick: SIMD2(1, 0), distance: 3000))
        XCTAssertEqual(mapper.advance(by: 0.1).move.x, 30000)
    }
}

final class MouseModeTests: XCTestCase {
    private var mapper: InputMapper!

    override func setUpWithError() throws { mapper = try InputMapper(.standard, mouseMode: true) }

    /// Runs the pointer for one 30 ms report and returns each step.
    private func steps(after state: GamepadState) -> [SIMD2<Float>] {
        _ = mapper.update(state)
        return (0..<4).map { _ in mapper.advance(by: 0.0075).move }
    }

    func testMovementIsSmoothAndNoneIsLost() {
        var steps: [SIMD2<Float>] = []
        for report in 0...20 { steps += self.steps(after: onDesk(x: UInt16(report) * 50)) }
        for _ in 0..<10 { steps += self.steps(after: onDesk(x: 1000)) }
        XCTAssertEqual(steps.reduce(.zero, +).x, 1000 * 0.7, accuracy: 1)
        XCTAssertLessThanOrEqual(steps.map(\.x).max()!, 14, "a report is worth 35 points and must not land at once")
    }

    func testPositionWrapsAround() {
        _ = steps(after: onDesk(x: 65500, y: 10))
        var moved = SIMD2<Float>.zero
        for _ in 0..<20 { moved += steps(after: onDesk(x: 64, y: 65436)).reduce(.zero, +) }
        XCTAssertEqual(moved.x, 70, accuracy: 1)
        XCTAssertEqual(moved.y, -77, accuracy: 1)
    }

    func testLiftingAndPuttingDownDoesNotMove() {
        _ = steps(after: onDesk(x: 100))
        XCTAssertEqual(steps(after: onDesk(x: 100, distance: 3000)).reduce(.zero, +), .zero)
        XCTAssertEqual(steps(after: onDesk(x: 9000)).reduce(.zero, +), .zero)
    }

    func testDistanceBetweenTheLimitsKeepsTheMode() {
        let click = HostInputChange(input: .mouse(.left), isDown: true)
        XCTAssertEqual(mapper.update(onDesk(.r, distance: 600)).first?.input, .key(3), "not a mouse yet")
        _ = mapper.update(onDesk())
        XCTAssertEqual(mapper.update(onDesk(.r, distance: 600)), [click], "still a mouse")
    }

    func testButtonsClickOnlyOnASurface() {
        XCTAssertEqual(mapper.update(onDesk([.r, .a])).map(\.input).contains(.mouse(.left)), true)
        XCTAssertEqual(mapper.update(onDesk(.zr)).last, HostInputChange(input: .mouse(.right), isDown: true))
        let lifted = mapper.update(onDesk(.r, distance: 3000))
        XCTAssertTrue(lifted.contains(HostInputChange(input: .key(3), isDown: true)), "R is F again")
        XCTAssertTrue(lifted.contains(HostInputChange(input: .mouse(.right), isDown: false)))
    }

    func testAHeldButtonKeepsItsMeaning() {
        let click = { HostInputChange(input: .mouse($0), isDown: $1) }
        XCTAssertEqual(mapper.update(onDesk(.zr)), [click(.right, true)])
        XCTAssertEqual(mapper.update(onDesk(.zr, distance: 3000)), [], "lifted, still held")
        XCTAssertEqual(mapper.update(onDesk(.zr)), [], "put down, still held")
        XCTAssertEqual(mapper.update(onDesk(distance: 3000)), [click(.right, false)])

        XCTAssertEqual(mapper.update(onDesk(.zr, distance: 3000)), [click(.left, true)], "pressed in the air")
        XCTAssertEqual(mapper.update(onDesk(.zr)), [])
        XCTAssertEqual(mapper.update(onDesk()), [click(.left, false)])
    }

    func testAButtonWithNoKeyDoesNotClickWhenPutDown() throws {
        var map = KeyMap.standard
        map.buttons["zr"] = nil
        mapper = try InputMapper(map, mouseMode: true)
        XCTAssertEqual(mapper.update(onDesk(.zr, distance: 3000)), [])
        XCTAssertEqual(mapper.update(onDesk(.zr)), [], "held since before it was a mouse")
        XCTAssertEqual(mapper.update(onDesk()), [])
        XCTAssertEqual(mapper.update(onDesk(.zr)), [HostInputChange(input: .mouse(.right), isDown: true)])
    }

    func testStickScrollsInsteadOfMoving() {
        _ = mapper.update(onDesk(stick: SIMD2(0, 1)))
        let step = mapper.advance(by: 0.1)
        XCTAssertEqual(step.scroll, SIMD2(0, 120))
        XCTAssertEqual(step.move, .zero)
    }

    func testNothingChangesWhileSwitchedOff() throws {
        mapper = try InputMapper(.standard)
        _ = steps(after: onDesk(x: 0))
        XCTAssertEqual(steps(after: onDesk(x: 500)).reduce(.zero, +), .zero)
        XCTAssertEqual(mapper.update(onDesk(.r)), [HostInputChange(input: .key(3), isDown: true)])
    }

    func testClickCounter() {
        var counter = ClickCounter()
        func press(_ button: MouseButton = .left, x: Float = 0, at time: TimeInterval) -> Int {
            counter.press(button, at: SIMD2(x, 0), time: time, interval: 0.5)
        }
        XCTAssertEqual(press(at: 0), 1)
        XCTAssertEqual(press(x: 3, at: 0.3), 2)
        XCTAssertEqual(press(at: 0.6), 3)
        XCTAssertEqual(press(at: 1.2), 1, "too late")
        XCTAssertEqual(press(x: 50, at: 1.3), 1, "too far")
        XCTAssertEqual(press(.right, x: 50, at: 1.4), 1, "another button")
    }
}

final class GyroTests: XCTestCase {
    private var mapper: InputMapper!
    private var reports: UInt32 = 0

    override func setUpWithError() throws { mapper = try InputMapper(.standard, gyroAiming: true) }

    /// Turns the right Joy-Con for a second and returns how far the pointer went.
    private func turn(
        _ rotation: SIMD3<Float>, up: SIMD3<Float> = SIMD3(0, 0, 1), holding buttons: Buttons = .zl
    ) -> SIMD2<Float> {
        var moved = SIMD2<Float>.zero
        var state = GamepadState()
        state.apply(JoyConInput(buttons: buttons, stick: .zero, batteryVolts: 4), from: .left)
        for _ in 0..<40 {
            reports += 1
            state.apply(
                JoyConInput(
                    buttons: [], stick: .zero, batteryVolts: 4, acceleration: up, rotation: rotation, counter: reports
                ),
                from: .right
            )
            _ = mapper.update(state)
            for _ in 0..<4 { moved += mapper.advance(by: 0.00625).move }
        }
        return moved
    }

    private func assertMoved(_ moved: SIMD2<Float>, _ expected: SIMD2<Float>, line: UInt = #line) {
        XCTAssertEqual(moved.x, expected.x, accuracy: 2, line: line)
        XCTAssertEqual(moved.y, expected.y, accuracy: 2, line: line)
    }

    func testTurningMovesThePointer() {
        assertMoved(turn(SIMD3(0, 0, -10)), SIMD2(300, 0)) // right
        assertMoved(turn(SIMD3(10, 0, 0)), SIMD2(0, -300)) // up
        assertMoved(turn(SIMD3(0, 10, 0)), .zero) // rolling in place
    }

    func testTurningRightWorksWhilePointingAtTheCeiling() {
        assertMoved(turn(SIMD3(0, -10, 0), up: SIMD3(0, 1, 0)), SIMD2(300, 0))
    }

    func testNeedsItsButton() throws {
        assertMoved(turn(SIMD3(0, 0, -10), holding: []), .zero)
        var map = KeyMap.standard
        map.gyroButton = ""
        mapper = try InputMapper(map, gyroAiming: true)
        assertMoved(turn(SIMD3(0, 0, -10), holding: []), SIMD2(300, 0))
        mapper = try InputMapper(map)
        assertMoved(turn(SIMD3(0, 0, -10), holding: []), .zero)
    }

    func testSmallTremorIsDamped() {
        XCTAssertLessThan(turn(SIMD3(0, 0, -0.3)).x, 2, "undamped, this would drift 9 points a second")
    }

    func testMovementStopsWhenReportsAreLate() {
        _ = turn(SIMD3(0, 0, -10))
        XCTAssertEqual(mapper.advance(by: 1).move.x, 30, accuracy: 8, "at most a tenth of a second more")
        XCTAssertFalse(mapper.isPointerActive)
    }
}

/// Runs reports through the gate and the key map, the way the app does.
final class InputGateTests: XCTestCase {
    private let mine = UUID()
    private let stranger = UUID()
    private var gate = InputGate()
    private var mapper: InputMapper!

    private let click = HostInput.mouse(.left)
    private let w = HostInput.key(13)

    override func setUpWithError() throws {
        gate = InputGate(approved: [mine])
        mapper = try InputMapper(.standard)
    }

    private func report(
        _ buttons: Buttons = [], stick: SIMD2<Float> = .zero, from joyCon: UUID, _ side: Side, at now: TimeInterval
    ) -> [HostInputChange] {
        let input = JoyConInput(buttons: buttons, stick: stick, batteryVolts: 4)
        return pass(gate.receive(input, from: joyCon, side: side, now: now))
    }

    private func pass(_ state: GamepadState?) -> [HostInputChange] {
        state.map { mapper.update($0) } ?? []
    }

    func testUnknownJoyConDoesNothingUntilApproved() {
        XCTAssertEqual(report(.zr, stick: SIMD2(1, 0), from: stranger, .right, at: 0), [])
        XCTAssertFalse(mapper.isPointerActive)

        gate.approve(stranger)
        XCTAssertEqual(report(.zr, from: stranger, .right, at: 0.1), [HostInputChange(input: click, isDown: true)])
    }

    func testUnknownJoyConCannotTakeAFreedSide() {
        XCTAssertEqual(report(.zr, from: mine, .right, at: 0), [HostInputChange(input: click, isDown: true)])
        XCTAssertEqual(pass(gate.disconnect(.right)), [HostInputChange(input: click, isDown: false)])
        XCTAssertEqual(report(.zr, stick: SIMD2(1, 0), from: stranger, .right, at: 1), [])
        XCTAssertFalse(mapper.isPointerActive)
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
        XCTAssertGreaterThan(mapper.advance(by: 0.1).move.x, 0)

        // The right one goes quiet. The left one pushes its stick up at 0.1 s.
        var changes: [HostInputChange] = []
        for step in 1...20 {
            let now = Double(step) / 10
            changes += report(stick: SIMD2(0, 1), from: left, .left, at: now)
            changes += pass(gate.releaseSilent(now: now))
        }
        XCTAssertEqual(changes, [HostInputChange(input: w, isDown: true), HostInputChange(input: click, isDown: false)])
        XCTAssertFalse(mapper.isPointerActive)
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
    /// The window tells people what games get, so its labels have to be true.
    func testEveryLabelledButtonReachesTheGame() {
        let idle = XboxReport.encode(GamepadState(), map: .standard)
        for side in Side.allCases {
            for name in KeyMap.buttons(on: side) {
                guard let button = KeyMap.button(named: name) else { return XCTFail(name) }
                var state = GamepadState()
                state.apply(JoyConInput(buttons: button, stick: .zero, batteryVolts: 4), from: side)
                for (map, seen) in [(GamepadMap.standard, state), (.sideways, state.sideways(side))] {
                    XCTAssertEqual(XboxReport.encode(seen, map: map) != idle, map.buttons[name] != nil, name)
                }
            }
        }
    }

    func testLayout() {
        XCTAssertEqual([UInt8](XboxReport.encode(state(), map: .standard)), bytes("01 ff7fff7fff7fff7f 0000 0000 00 00 00 00"))
        let busy = state([.b, .zl, .up, .right, .plus, .capture], left: SIMD2(-1, 1), right: SIMD2(1, -1))
        XCTAssertEqual([UInt8](XboxReport.encode(busy, map: .standard)), bytes("01 00000000ffffffff ff03 0000 02 01 08 01"))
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
        XCTAssertEqual(inputBits / 8 + 1, XboxReport.encode(state(), map: .standard).count)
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
        XCTAssertNil(XboxReport.decodeRumble(XboxReport.encode(state(), map: .standard)))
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
        try XCTSkipUnless(Accessibility.isAllowed(askingUser: false), "needs the Accessibility permission")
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

    func testMouseSensorMovesThePointer() throws {
        output = try KeyboardOutput(.standard, mouseMode: true)
        let start = try XCTUnwrap(CGEvent(source: nil)).location
        let step: UInt16 = start.x > 400 ? 0 &- 20 : 20
        for index in 0..<20 {
            output.update(onDesk(x: step &* UInt16(index)))
            RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        }
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        let end = try XCTUnwrap(CGEvent(source: nil)).location
        XCTAssertEqual(abs(end.x - start.x), 19 * 20 * 0.7, accuracy: 3)
        XCTAssertEqual(end.y, start.y, accuracy: 1)
    }

    /// Uses the middle button, which does the least on the Mac running this.
    func testQuickClicksMakeADoubleClick() throws {
        output = try KeyboardOutput(.standard, mouseMode: true)
        let events = try events(of: [.otherMouseDown, .otherMouseUp]) {
            for buttons in [Buttons.rightStick, [], .rightStick, []] {
                output.update(onDesk(buttons))
                RunLoop.main.run(until: Date().addingTimeInterval(0.03))
            }
        }
        XCTAssertEqual(events.map { $0.getIntegerValueField(.mouseEventClickState) }, [1, 1, 2, 2])
    }

    /// macOS has to see Command on the key itself, not only shortly before it.
    func testACombinationArrivesAsOne() throws {
        var map = KeyMap.standard
        map.buttons["home"] = "shift+command+f12"
        output = try KeyboardOutput(map)
        let events = try events(of: [.keyDown, .keyUp, .flagsChanged]) {
            output.update(state(.home))
            output.update(state())
        }
        let both: CGEventFlags = [.maskShift, .maskCommand]
        XCTAssertEqual(events.map(\.type), [.flagsChanged, .flagsChanged, .keyDown, .keyUp, .flagsChanged, .flagsChanged])
        XCTAssertEqual(events.map { $0.flags.contains(both) }, [false, true, true, true, false, false])
        XCTAssertEqual(events.last?.flags.isDisjoint(with: both), true, "nothing is left held")
    }

    func testStickScrollsInMouseMode() throws {
        output = try KeyboardOutput(.standard, mouseMode: true)
        let events = try events(of: [.scrollWheel]) {
            output.update(onDesk(stick: SIMD2(0, 1)))
            RunLoop.main.run(until: Date().addingTimeInterval(0.2))
            output.update(onDesk())
        }
        let distance = events.reduce(0) { $0 + $1.getIntegerValueField(.scrollWheelEventPointDeltaAxis1) }
        XCTAssertGreaterThan(distance, 120, "up is positive")
    }

    /// The events macOS delivers while `body` runs.
    private func events(of types: [CGEventType], during body: () -> Void) throws -> [CGEvent] {
        final class Recorder { var events: [CGEvent] = [] }
        let recorder = Recorder()
        let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .tailAppendEventTap, options: .listenOnly,
            eventsOfInterest: types.reduce(0) { $0 | 1 << CGEventMask($1.rawValue) },
            callback: { _, _, event, recorder in
                if let recorder, let copy = event.copy() {
                    Unmanaged<Recorder>.fromOpaque(recorder).takeUnretainedValue().events.append(copy)
                }
                return Unmanaged.passUnretained(event)
            },
            userInfo: Unmanaged.passUnretained(recorder).toOpaque()
        )
        guard let tap else { throw XCTSkip("macOS refused an event tap") }
        defer { CFMachPortInvalidate(tap) }
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
        body()
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        return recorder.events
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
