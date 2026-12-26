import XCTest
@testable import JoyBridge
@testable import JoyConKit

private func profile(_ name: String, output: OutputKind = .gamepad) -> Profile {
    Profile(name: name, output: output, isMouseModeOn: false, isGyroOn: true, keyMap: .standard)
}

final class ProfileListTests: XCTestCase {
    func testEachProfileKeepsItsOwnSettings() {
        var list = ProfileList(profile("Desktop", output: .keyboard))
        list.addCopy(named: "Palworld")
        XCTAssertEqual(list.active.name, "Palworld")
        XCTAssertEqual(list.active.output, .keyboard, "a new profile starts as a copy")
        list.active.output = .gamepad
        list.active.keyMap.gyroStickFullTurn = 240
        list.choose("Desktop")
        XCTAssertEqual(list.active, profile("Desktop", output: .keyboard))
        list.choose("Palworld")
        XCTAssertEqual(list.active.keyMap.gyroStickFullTurn, 240)
        list.choose("Nothing by this name")
        XCTAssertEqual(list.active.name, "Palworld")
    }

    func testNoTwoShareAName() {
        var list = ProfileList(profile("Desktop"))
        list.addCopy(named: " desktop ")
        list.addCopy(named: "")
        list.addCopy(named: "Desktop")
        XCTAssertEqual(list.names, ["Desktop", "desktop 2", "Profile", "Desktop 3"])
        list.renameActive(to: "DESKTOP 3")
        XCTAssertEqual(list.active.name, "DESKTOP 3")
        list.renameActive(to: "profile")
        XCTAssertEqual(list.active.name, "profile 2")
        list.renameActive(to: "  ")
        XCTAssertEqual(list.active.name, "profile 2")
    }

    func testALongNameSurvivesTheFile() throws {
        let long = String(repeating: "Palworld ", count: 9)
        var list = ProfileList(profile("One"))
        for _ in 0..<12 { list.addCopy(named: long) }
        XCTAssertEqual(Set(list.names).count, 13)
        XCTAssertTrue(list.names.allSatisfy { $0.count <= 40 }, "\(list.names)")
        for name in list.names {
            list.choose(name)
            XCTAssertEqual(try ProfileList.load(from: list.json()), list, name)
        }
    }

    func testTheLastProfileStays() {
        var list = ProfileList(profile("One"))
        list.addCopy(named: "Two")
        list.removeActive()
        XCTAssertEqual(list.active.name, "One")
        list.removeActive()
        XCTAssertEqual(list.names, ["One"])
    }

    func testSurvivesTheFile() throws {
        var list = ProfileList(profile("One"))
        list.addCopy(named: "Two")
        list.choose("One")
        XCTAssertEqual(try ProfileList.load(from: list.json()), list)
    }

    func testAFileEditedByHand() throws {
        var list = ProfileList(profile("One"))
        list.addCopy(named: "Two")
        list.active.keyMap.mouseSpeed = 1_000_000
        let text = String(decoding: try list.json(), as: UTF8.self)
        let twins = try ProfileList.load(from: Data(text.replacingOccurrences(of: "\"One\"", with: "\"Two\"").utf8))
        XCTAssertEqual(twins.names, ["Two", "Two 2"])
        let lost = try ProfileList.load(from: Data(
            text.replacingOccurrences(of: "\"current\" : \"Two\"", with: "\"current\" : \"Three\"").utf8
        ))
        XCTAssertEqual(lost.active.name, "One")
        XCTAssertEqual(twins.active.keyMap.mouseSpeed, 1200)

        XCTAssertThrowsError(try ProfileList.load(from: Data(
            text.replacingOccurrences(of: "\"mouseSpeed\"", with: "\"mouzeSpeed\"").utf8
        ))) { XCTAssertTrue($0.localizedDescription.hasPrefix("profiles.1.keyMap: there is no setting"), "\($0)") }
        XCTAssertThrowsError(try ProfileList.load(from: Data(#"{"current": "", "profiles": []}"#.utf8)))
    }
}

final class ProfileFileTests: XCTestCase {
    private let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    private var file: ProfileFile { ProfileFile(folder: folder) }

    override func setUpWithError() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    func testTheOldKeyMapBecomesTheFirstProfile() throws {
        var old = KeyMap.standard
        old.buttons["home"] = "m"
        let data = try old.json()
        try data.write(to: folder.appending(path: "keymap.json"))
        let (list, problem) = file.load(fallback: profile("Default"))
        XCTAssertNil(problem)
        XCTAssertEqual(list.names, ["Default"])
        XCTAssertEqual(list.active.keyMap, old)

        try file.save(list)
        XCTAssertEqual(try Data(contentsOf: folder.appending(path: "keymap.json")), data, "the old file is left alone")
        XCTAssertEqual(file.load(fallback: profile("Other")).list, list)
    }

    func testADamagedFileIsKept() throws {
        let damaged = Data("{".utf8)
        try damaged.write(to: folder.appending(path: "profiles.json"))
        let (list, problem) = file.load(fallback: profile("Default"))
        XCTAssertEqual(list, ProfileList(profile("Default")))
        XCTAssertTrue(problem?.contains("profiles.json.bak") == true, problem ?? "no problem reported")
        XCTAssertEqual(try Data(contentsOf: folder.appending(path: "profiles.json.bak")), damaged)
    }

    func testStartsWithoutAnyFile() {
        let (list, problem) = file.load(fallback: profile("Default"))
        XCTAssertNil(problem)
        XCTAssertEqual(list, ProfileList(profile("Default")))
    }
}

final class HeldInputTests: XCTestCase {
    private func state(_ buttons: Buttons, stick: SIMD2<Float> = .zero) -> GamepadState {
        var state = GamepadState()
        state.apply(JoyConInput(buttons: buttons, stick: stick, batteryVolts: 4), from: .right)
        return state
    }

    func testAHeldButtonWaitsUntilItIsLetGo() {
        var held = HeldInput(state(.b))
        XCTAssertEqual(held.remove(from: state([.b, .a])).buttons, .a, "a new press goes through")
        XCTAssertEqual(held.remove(from: state([])).buttons, [])
        XCTAssertEqual(held.remove(from: state(.b)).buttons, .b)
    }

    func testAHeldStickWaitsUntilItIsCentered() {
        var held = HeldInput(state([], stick: SIMD2(1, 0)))
        XCTAssertEqual(held.remove(from: state([], stick: SIMD2(0.6, 0))).rightStick, .zero)
        XCTAssertEqual(held.remove(from: state([], stick: SIMD2(0.1, 0))).rightStick, SIMD2(0.1, 0))
        XCTAssertEqual(held.remove(from: state([], stick: SIMD2(1, 0))).rightStick, SIMD2(1, 0))
    }
}

final class PlayerLightsTests: XCTestCase {
    /// Nintendo's chart, read from the top when upright and from the left when
    /// sideways. The left Joy-Con's top is on the left then, the right one's on
    /// the right.
    func testMatchesNintendosChart() {
        for side in Side.allCases {
            XCTAssertEqual(PlayerLights.pattern(player: 1, side: side, isSideways: false), 0b0001)
            XCTAssertEqual(PlayerLights.pattern(player: 2, side: side, isSideways: false), 0b0011)
            XCTAssertEqual(PlayerLights.pattern(player: 0, side: side, isSideways: false), 0)
        }
        XCTAssertEqual(PlayerLights.pattern(player: 1, side: .left, isSideways: true), 0b0001)
        XCTAssertEqual(PlayerLights.pattern(player: 2, side: .left, isSideways: true), 0b0011)
        XCTAssertEqual(PlayerLights.pattern(player: 1, side: .right, isSideways: true), 0b1000)
        XCTAssertEqual(PlayerLights.pattern(player: 2, side: .right, isSideways: true), 0b1100)
    }
}

final class LiveSettingsTests: XCTestCase {
    /// Dragging a slider with the Joy-Con's own click must not drop the slider.
    func testAHeldButtonSurvivesAChange() throws {
        var mapper = try InputMapper(.standard)
        var state = GamepadState()
        state.apply(JoyConInput(buttons: .zr, stick: .zero, batteryVolts: 4), from: .right)
        XCTAssertEqual(mapper.update(state), [HostInputChange(input: .mouse(.left), isDown: true)])

        var map = KeyMap.standard
        map.mouseSpeed = 2000
        map.buttons["zr"] = "space"
        try mapper.use(map, mouseMode: false, gyroAiming: false)
        XCTAssertEqual(mapper.update(state), [], "still the click it started as")
        XCTAssertEqual(mapper.update(GamepadState()), [HostInputChange(input: .mouse(.left), isDown: false)])
        XCTAssertEqual(mapper.update(state), [HostInputChange(input: .key(49), isDown: true)])

        map.buttons["zr"] = "no such key"
        XCTAssertThrowsError(try mapper.use(map, mouseMode: false, gyroAiming: false))
        XCTAssertEqual(mapper.update(GamepadState()), [HostInputChange(input: .key(49), isDown: false)])
    }
}
