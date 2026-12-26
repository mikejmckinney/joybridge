import XCTest
@testable import JoyConKit

private func state(
    left: SIMD2<Float> = .zero, right: SIMD2<Float> = .zero, distance: UInt16 = 3000, rotation: SIMD3<Float> = .zero,
    buttons: Buttons = [], counter: UInt32 = 0
) -> GamepadState {
    var state = GamepadState()
    state.apply(JoyConInput(buttons: buttons, stick: left, batteryVolts: 4), from: .left)
    state.apply(
        JoyConInput(
            buttons: [], stick: right, batteryVolts: 4, mouse: MouseSample(x: 0, y: 0, distance: distance),
            acceleration: SIMD3(0, 0, 1), rotation: rotation, counter: counter
        ),
        from: .right
    )
    return state
}

final class DeadZoneTests: XCTestCase {
    func testARestingStickIsStillAndAFullTiltStaysFull() {
        var map = KeyMap.standard
        map.leftDeadZone = 0.2
        func left(_ stick: SIMD2<Float>) -> SIMD2<Float> { map.withoutDeadZones(state(left: stick)).leftStick }
        XCTAssertEqual(left(SIMD2(0.1, -0.15)), .zero)
        XCTAssertEqual(left(SIMD2(0, 1)), SIMD2(0, 1))
        XCTAssertEqual(left(SIMD2(-0.6, 0)).x, -0.5, accuracy: 0.001)
        XCTAssertEqual(left(SIMD2(0.201, 0)).x, 0.001, accuracy: 0.001, "no jump at the edge")
        XCTAssertEqual(map.withoutDeadZones(state(right: SIMD2(0.1, 0))).rightStick, SIMD2(0.1, 0), "the other stick")
    }

    /// A stick can rest further out than what counts as held after a pause.
    func testAWornStickIsNotTakenForAHeldOne() {
        var map = KeyMap.standard
        map.leftDeadZone = 0.45
        func clean(_ x: Float) -> GamepadState { map.withoutDeadZones(state(left: SIMD2(x, 0))) }
        var held = HeldInput(clean(0.4))
        XCTAssertEqual(held.remove(from: clean(0.4)).leftStick, .zero)
        XCTAssertEqual(held.remove(from: clean(1)).leftStick, SIMD2(1, 0), "it works at once")
    }

    /// The pointer has a small zone of its own. The two must not add up.
    func testASmallZoneChangesNothingForThePointer() throws {
        func distance(_ zone: Float) throws -> Float {
            var map = KeyMap.standard
            map.rightDeadZone = zone
            var mapper = try InputMapper(map)
            _ = mapper.update(map.withoutDeadZones(state(right: SIMD2(0.6, 0))))
            return mapper.advance(by: 0.5).move.x
        }
        XCTAssertGreaterThan(try distance(0), 100)
        XCTAssertEqual(try distance(0.08), try distance(0), accuracy: 1)
        XCTAssertEqual(try distance(0.12), try distance(0), accuracy: 1)
        XCTAssertLessThan(try distance(0.3), try distance(0))
    }
}

final class InversionTests: XCTestCase {
    private func moved(_ map: KeyMap, _ state: GamepadState, mouseMode: Bool = false) throws -> PointerStep {
        var mapper = try InputMapper(map, mouseMode: mouseMode)
        _ = mapper.update(state)
        return mapper.advance(by: 0.1)
    }

    func testThePointerGoesTheOtherWayUp() throws {
        var map = KeyMap.standard
        let stick = state(right: SIMD2(0.7, 0.7))
        let usual = try moved(map, stick).move
        map.invertPointer = true
        XCTAssertEqual(try moved(map, stick).move, SIMD2(usual.x, -usual.y))
        XCTAssertLessThan(usual.y, 0)
    }

    func testNaturalScrollingTurnsThePageAround() throws {
        var map = KeyMap.standard
        let stick = state(right: SIMD2(0, 1), distance: 20)
        let usual = try moved(map, stick, mouseMode: true).scroll
        map.naturalScrolling = true
        XCTAssertEqual(try moved(map, stick, mouseMode: true).scroll, -usual)
        XCTAssertGreaterThan(usual.y, 0)
    }

    func testTheGyroAimsDownWhenTiltedUp() throws {
        for inverted in [false, true] {
            var map = KeyMap.standard
            map.invertGyro = inverted
            var mapper = try InputMapper(map, gyroAiming: true), gyro = try GyroStick(map)
            var moved = SIMD2<Float>.zero, stick = SIMD2<Float>.zero
            for tick in 0..<10 {
                let up = state(rotation: SIMD3(20, 0, 0), buttons: .zl, counter: UInt32(tick))
                _ = mapper.update(up)
                moved += mapper.advance(by: 0.03).move
                stick = gyro.rightStick(up, now: Double(tick) * 0.03)
            }
            XCTAssertEqual(moved.y > 0, inverted, "the pointer's y points down")
            XCTAssertEqual(stick.y < 0, inverted)
            XCTAssertEqual(moved.x, 0, accuracy: 1)
        }
    }
}

final class SmoothingTests: XCTestCase {
    /// The turning speed after each report, to the right.
    private func speeds(_ turns: [Float], smoothing: Float) -> [Float] {
        var turn = GyroTurn()
        return turns.enumerated().map { index, speed in
            let state = state(rotation: SIMD3(0, 0, -speed), counter: UInt32(index))
            XCTAssertTrue(turn.update(state.input(.right), smoothing: smoothing))
            return turn.speed.x
        }
    }

    func testATremorShrinks() {
        let tremor = (0..<40).map { Float($0 % 2 == 0 ? 6 : -6) }
        XCTAssertEqual(speeds(tremor, smoothing: 0).last!, -6, accuracy: 0.01)
        XCTAssertLessThan(abs(speeds(tremor, smoothing: 0.8).last!), 1)
    }

    func testAQuickTurnIsNotDelayed() {
        XCTAssertEqual(speeds([0, 90], smoothing: 0.9).last!, 90, accuracy: 0.01)
    }

    /// The view must end up where the hand does, not beyond it.
    func testEveryTurnGoesAsFarAsTheHand() {
        for turn in [
            [Float](repeating: 15, count: 30), [180], [180, 45, 20], [90, -90, 90], [10, 200, -40],
        ] {
            let speeds = speeds(turn + [Float](repeating: 0, count: 120), smoothing: 0.9)
            XCTAssertEqual(speeds.reduce(0, +), turn.reduce(0, +), accuracy: 0.5, "\(turn)")
        }
    }

    func testAQuickTurnStopsWithTheHand() {
        XCTAssertEqual(speeds([180, 0], smoothing: 0.9).last!, 0, accuracy: 0.01)
        XCTAssertEqual(speeds([180, -180], smoothing: 0.9).last!, -180, accuracy: 0.01)
    }
}

final class RumbleStrengthTests: XCTestCase {
    func testScalesBothMotorsAndStaysUnderTheLimit() {
        XCTAssertEqual(Rumble.full.scaled(by: 0.5), Rumble(low: 0.5, high: 0.5))
        XCTAssertEqual(Rumble(low: 1, high: 0.4).scaled(by: 0), .off)
        XCTAssertEqual(Rumble.full.scaled(by: 1).packet(counter: 0), Rumble.full.packet(counter: 0))
    }
}

final class SwapPlayersTests: XCTestCase {
    /// A long effect ends when it would go on in the wrong hand or too strongly.
    func testAChangeStopsWhatShakes() {
        let old = Profile(name: "One", output: .twoGamepads, isMouseModeOn: false, isGyroOn: false, keyMap: .standard)
        var player = RumblePlayer()
        for change: (inout Profile) -> Void in [{ $0.isSwapped = true }, { $0.keyMap.rumbleStrength = 0 }] {
            player.play(.full, for: 60, now: 0)
            XCTAssertNotNil(player.nextPacket(now: 1))
            var new = old
            change(&new)
            if !new.keepsRumble(of: old) { player.play(.off, for: 0, now: 2) }
            XCTAssertEqual(player.nextPacket(now: 2)?.dropFirst(2), Rumble.off.packet(counter: 0).dropFirst(2))
            XCTAssertNil(player.nextPacket(now: 3))
        }
        var other = old
        other.keyMap.mouseSpeed = 200
        XCTAssertTrue(other.keepsRumble(of: old))
    }

    func testIsPartOfTheProfile() throws {
        var profile = Profile(name: "One", output: .twoGamepads, isMouseModeOn: false, isGyroOn: false, keyMap: .standard)
        XCTAssertEqual(profile.players, [.left, .right])
        profile.isSwapped = true
        XCTAssertEqual(profile.players, [.right, .left])
        let list = ProfileList(profile)
        XCTAssertEqual(try ProfileList.load(from: list.json()), list)
    }
}
