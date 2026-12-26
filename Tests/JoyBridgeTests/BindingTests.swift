import XCTest
@testable import JoyBridge
@testable import JoyConKit

private func state(_ buttons: Buttons = [], left: SIMD2<Float> = .zero) -> GamepadState {
    var state = GamepadState()
    state.apply(JoyConInput(buttons: buttons.intersection(.on(.left)), stick: left, batteryVolts: 4), from: .left)
    state.apply(JoyConInput(buttons: buttons.intersection(.on(.right)), stick: .zero, batteryVolts: 4), from: .right)
    return state
}

final class CombinationTests: XCTestCase {
    private let command = HostInput.key(55), shift = HostInput.key(56), c = HostInput.key(8), v = HostInput.key(9)

    private func mapper(_ buttons: [String: String], up: String? = nil) throws -> InputMapper {
        var map = KeyMap.standard
        map.buttons = buttons
        map.leftStick = KeyMap.Stick(up: up)
        return try InputMapper(map)
    }

    func testModifiersGoDownFirstAndUpLast() throws {
        var mapper = try mapper(["a": "shift+command+c"])
        let down = mapper.update(state(.a))
        XCTAssertEqual(Set(down.prefix(2).map(\.input)), [shift, command])
        XCTAssertEqual(down.last, HostInputChange(input: c, isDown: true))
        let up = mapper.update(state())
        XCTAssertEqual(up.first, HostInputChange(input: c, isDown: false))
        XCTAssertEqual(Set(up.dropFirst().map(\.input)), [shift, command])
    }

    func testASharedModifierStaysDown() throws {
        var mapper = try mapper(["a": "command+c", "b": "command+v"])
        _ = mapper.update(state(.a))
        XCTAssertEqual(mapper.update(state([.a, .b])), [HostInputChange(input: v, isDown: true)])
        XCTAssertEqual(mapper.update(state(.b)), [HostInputChange(input: c, isDown: false)])
        XCTAssertEqual(mapper.update(state()).map(\.input), [v, command])
    }

    func testAStickPressesThemToo() throws {
        var mapper = try mapper([:], up: "command+c")
        XCTAssertEqual(mapper.update(state(left: SIMD2(0, 0.35))), [])
        XCTAssertEqual(mapper.update(state(left: SIMD2(0, 0.45))).map(\.input), [command, c])
        XCTAssertEqual(mapper.update(state(left: SIMD2(0, 0.35))), [], "no chatter")
    }

    func testMistakesNameTheKey() {
        XCTAssertThrowsError(try mapper(["a": "command+see"])) {
            XCTAssertTrue($0.localizedDescription.contains("\"see\""), "\($0)")
        }
        XCTAssertThrowsError(try mapper(["a": ""]))
        XCTAssertThrowsError(try mapper(["a": "+"]))
    }

    func testLabelsReadLikeMacMenus() {
        XCTAssertEqual(actionLabel("shift+command+4"), "⇧⌘4")
        XCTAssertEqual(actionLabel("command+leftmouse"), "⌘Left click")
        XCTAssertEqual(actionLabel("shift+command"), "⇧⌘")
        XCTAssertEqual(actionLabel("command"), "Command")
        XCTAssertEqual(actionLabel(nil), "None")
    }
}

final class KeyRecordingTests: XCTestCase {
    func testRecordsAKeyWithWhatIsHeld() {
        var recording = KeyRecording()
        XCTAssertEqual(recording.press(49, held: []), "space")
        XCTAssertEqual(recording.press(8, held: ["command", "control"]), "control+command+c")
        XCTAssertNil(recording.press(200, held: []))
    }

    func testModifiersCountOnceTheyAreLetGo() {
        var recording = KeyRecording()
        XCTAssertNil(recording.changeModifier(60, held: ["shift"]))
        XCTAssertEqual(recording.changeModifier(60, held: []), "rightshift")
        XCTAssertNil(recording.changeModifier(56, held: ["shift"]))
        XCTAssertNil(recording.changeModifier(55, held: ["shift", "command"]))
        XCTAssertNil(recording.changeModifier(56, held: ["command"]))
        XCTAssertEqual(recording.changeModifier(55, held: []), "shift+command")
        XCTAssertNil(recording.changeModifier(57, held: []), "Caps Lock is no key to hold")
    }

    func testAModifierUsedWithAnUnknownKeyIsNotRecorded() {
        var recording = KeyRecording()
        XCTAssertNil(recording.changeModifier(55, held: ["command"]))
        XCTAssertNil(recording.changeModifier(56, held: ["command", "shift"]))
        XCTAssertNil(recording.press(82, held: ["command", "shift"]), "0 on the keypad")
        XCTAssertNil(recording.changeModifier(56, held: ["command"]))
        XCTAssertNil(recording.changeModifier(55, held: []))
        XCTAssertNil(recording.press(82, held: []))
        XCTAssertNil(recording.changeModifier(55, held: ["command"]))
        XCTAssertEqual(recording.changeModifier(55, held: []), "command", "the next try works")
    }

    /// Recording and the grid in the editor have to agree on the names.
    func testEveryKeyCodeHasOneName() {
        for name in KeyMap.keyGroups.dropFirst().joined() {
            guard case .key(let code)? = hostInputNames[name] else { return XCTFail(name) }
            XCTAssertEqual(KeyMap.name(ofKey: code), name)
        }
    }
}

final class ClashTests: XCTestCase {
    /// The editor says that such a stick moves the pointer, and nothing else.
    func testAPointerStickKeepsItsKeysWithoutPressingThem() throws {
        var map = KeyMap.standard
        let w = HostInput.key(13)
        var mapper = try InputMapper(map)
        XCTAssertEqual(mapper.update(state(left: SIMD2(0, 1))), [HostInputChange(input: w, isDown: true)])
        map.leftStick.mouse = true
        try mapper.use(map, mouseMode: false, gyroAiming: false)
        XCTAssertEqual(mapper.update(state(left: SIMD2(0, 1))), [HostInputChange(input: w, isDown: false)])
        XCTAssertEqual(mapper.update(state(left: SIMD2(0, -1))), [])
        XCTAssertTrue(mapper.isPointerActive)
        map.leftStick.mouse = false
        try mapper.use(map, mouseMode: false, gyroAiming: false)
        XCTAssertEqual(mapper.update(state(left: SIMD2(0, 1))), [HostInputChange(input: w, isDown: true)])
    }

    func testFindsWhatElsePressesAKey() {
        var map = KeyMap.standard
        XCTAssertEqual(map.slots(pressing: "space", besides: .button("a")), [.button("b")])
        XCTAssertEqual(map.slots(pressing: "space", besides: .button("b")), [], "a button doesn't clash with itself")
        XCTAssertEqual(map.slots(pressing: "w", besides: .button("a")), [.stick(.left, .up)])
        map.leftStick.mouse = true
        XCTAssertEqual(map.slots(pressing: "w", besides: .button("a")), [], "a pointer stick presses no keys")
        map.buttons["home"] = "command+shift+c"
        XCTAssertEqual(map.slots(pressing: "shift+command+c", besides: .button("a")), [.button("home")])
        XCTAssertEqual(map.slots(pressing: "c", besides: .button("a")), [.button("rightStick")])
    }

    func testASlotReadsAndWritesItsPlace() {
        var map = KeyMap.standard
        map[.stick(.right, .left)] = "j"
        map[.button("home")] = "h"
        map[.button("a")] = nil
        XCTAssertEqual(map.rightStick.left, "j")
        XCTAssertEqual(map.buttons["home"], "h")
        XCTAssertNil(map.buttons["a"])
        XCTAssertEqual(map[.stick(.left, .down)], "s")
    }
}

final class GamepadMapTests: XCTestCase {
    func testButtonsCanBeMovedAndTakenAway() {
        var map = GamepadMap.standard
        map.buttons["zl"] = .lb
        map.buttons["leftSL"] = .up
        map.buttons["b"] = nil
        let report = [UInt8](XboxReport.encode(state([.zl, .leftSL, .b]), map: map))
        XCTAssertEqual(report[14], 0x40, "LB only")
        XCTAssertEqual(report[9], 0, "no longer LT")
        XCTAssertEqual(report[13], 1, "d-pad up")
    }

    func testTwoButtonsCanShareOne() {
        var map = GamepadMap.standard
        map.buttons["c"] = .a
        for buttons in [Buttons.c, .b, [.c, .b]] {
            XCTAssertEqual([UInt8](XboxReport.encode(state(buttons), map: map))[14], 0x01)
        }
    }

    func testSurvivesTheFile() throws {
        var profile = Profile(name: "One", output: .gamepad, isMouseModeOn: false, isGyroOn: false, keyMap: .standard)
        profile.gamepad.buttons["home"] = .share
        profile.twoGamepads.buttons["a"] = nil
        let list = ProfileList(profile)
        XCTAssertEqual(try ProfileList.load(from: list.json()), list)

        let text = String(decoding: try list.json(), as: UTF8.self)
        XCTAssertThrowsError(try ProfileList.load(from: Data(text.replacingOccurrences(of: "\"home\" : \"share\"", with: "\"hoem\" : \"share\"").utf8))) {
            XCTAssertEqual($0.localizedDescription, "profiles.1.gamepad: there is no button named \"hoem\"")
        }
    }

    /// JoyBridge 0.1.7 saved profiles without gamepad buttons.
    func testAnOlderProfileGetsTheStandardButtons() throws {
        let map = String(decoding: try KeyMap.standard.json(), as: UTF8.self)
        let list = try ProfileList.load(from: Data("""
            {"current": "One", "profiles": [
                {"name": "One", "output": "gamepad", "mouseMode": true, "gyroAiming": false, "keyMap": \(map)}
            ]}
            """.utf8))
        XCTAssertEqual(list.active.gamepad, .standard)
        XCTAssertEqual(list.active.twoGamepads, .sideways)
        XCTAssertTrue(list.active.isMouseModeOn)
    }

    func testNoXboxButtonIsMissingOrDoubled() {
        XCTAssertEqual(GamepadMap.standard.buttons.count, XboxButton.allCases.count)
        XCTAssertEqual(Set(GamepadMap.standard.buttons.values), Set(XboxButton.allCases))
        XCTAssertEqual(GamepadMap.sideways.buttons.count, 23, "every button of both Joy-Cons")
        for side in Side.allCases {
            let used = KeyMap.buttons(on: side).compactMap { GamepadMap.sideways.buttons[$0] }
            XCTAssertEqual(used.count, Set(used).count, "\(side)")
        }
    }
}

final class HistoryTests: XCTestCase {
    private func list(_ speed: Float) -> ProfileList {
        var map = KeyMap.standard
        map.mouseSpeed = speed
        return ProfileList(Profile(name: "One", output: .keyboard, isMouseModeOn: false, isGyroOn: false, keyMap: map))
    }

    func testUndoGoesBackStepByStep() {
        var history = History()
        XCTAssertNil(history.last)
        history.add("A", before: list(1), now: 0)
        history.add("A", before: list(2), now: 0.1)
        XCTAssertEqual(history.last?.name, "A")
        XCTAssertEqual(history.undo(list(3)), list(2), "only sliders are taken together")
        XCTAssertEqual(history.undo(list(2)), list(1))
        XCTAssertNil(history.undo(list(1)))
    }

    func testDraggingASliderIsOneStep() {
        var history = History()
        for tick in 0..<200 { history.add("Speed", before: list(Float(tick)), slider: 1, now: Double(tick) / 60) }
        history.add("Speed", before: list(300), slider: 2, now: 3.4)
        history.add("Speed", before: list(500), slider: 2, now: 10)
        XCTAssertEqual(history.undo(list(600)), list(500), "a second drag later is its own step")
        XCTAssertEqual(history.undo(list(500)), list(300), "so is another slider with the same name")
        XCTAssertEqual(history.undo(list(300)), list(0))
        XCTAssertNil(history.last)
    }

    func testTheSameSliderInTwoProfiles() {
        var history = History(), profiles = list(1)
        profiles.addCopy(named: "Two")
        profiles.choose("One")
        func setSpeed(_ speed: Float, now: TimeInterval) {
            history.add("Speed", before: profiles, slider: 1, now: now)
            profiles.active.keyMap.mouseSpeed = speed
        }
        setSpeed(10, now: 0)
        profiles.choose("Two")
        setSpeed(20, now: 0.2)

        profiles = history.undo(profiles)!
        XCTAssertEqual(profiles.active.name, "Two")
        XCTAssertEqual(profiles.active.keyMap.mouseSpeed, 1)
        XCTAssertEqual(history.last?.profile, "One")
        profiles = history.undo(profiles)!
        XCTAssertEqual(profiles.active.name, "Two", "undoing doesn't switch the profile")
        profiles.choose("One")
        XCTAssertEqual(profiles.active.keyMap.mouseSpeed, 1)
    }

    func testUndoingADeletionGoesBackToTheProfile() {
        var history = History(), profiles = list(1)
        profiles.addCopy(named: "Two")
        history.add("Delete profile", before: profiles, now: 0)
        profiles.removeActive()
        XCTAssertEqual(history.undo(profiles)?.active.name, "Two")
    }
}
