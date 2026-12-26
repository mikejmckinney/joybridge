import XCTest
@testable import JoyConKit

/// A game that turns its view with the right stick.
private struct Game {
    var deadZone: Float = 0.25
    var fullTurn: Float = 150
    var view = SIMD2<Float>.zero

    mutating func run(_ stick: SIMD2<Float>, for seconds: Float) {
        let tilt = length(stick)
        guard tilt > deadZone else { return }
        view += stick / tilt * min(1, (tilt - deadZone) / (1 - deadZone)) * fullTurn * seconds
    }
}

private func state(
    _ rotation: SIMD3<Float> = .zero, thumb: SIMD2<Float> = .zero, holding left: Buttons = .zl, _ right: Buttons = [],
    report: Int = 0
) -> GamepadState {
    var state = GamepadState()
    state.apply(JoyConInput(buttons: left, stick: .zero, batteryVolts: 4), from: .left)
    state.apply(
        JoyConInput(
            buttons: right, stick: thumb, batteryVolts: 4, acceleration: SIMD3(0, 0, 1), rotation: rotation,
            counter: UInt32(report)
        ),
        from: .right
    )
    return state
}

final class GyroStickTests: XCTestCase {
    private var game = Game()
    private var map = KeyMap.standard
    private var now: TimeInterval = 0

    override func setUp() {
        map.gyroStickStart = game.deadZone
        map.gyroStickFullTurn = game.fullTurn
    }

    /// Plays reports into the game a millisecond at a time, the way the app
    /// does: once per report, once when the left Joy-Con reports in between,
    /// and once when the stick's move ends.
    private func play(
        _ rotations: [SIMD3<Float>], every gaps: [Int] = [30], thumb: SIMD2<Float> = .zero, holding left: Buttons = .zl
    ) throws {
        var gyro = try GyroStick(map)
        for (index, rotation) in rotations.enumerated() {
            let current = state(rotation, thumb: thumb, holding: left, report: index + 1)
            var stick = gyro.rightStick(current, now: now)
            let gap = gaps[index % gaps.count]
            for millisecond in 0..<gap {
                game.run(stick, for: 0.001)
                now += 0.001
                let isLeftReport = millisecond == gap / 2
                let isMoveOver = gyro.movesUntil.map { now >= $0 } == true
                if isLeftReport || isMoveOver { stick = gyro.rightStick(current, now: now) }
            }
        }
    }

    private func assertView(_ x: Float, _ y: Float, line: UInt = #line) {
        XCTAssertEqual(game.view.x, x, accuracy: 2, line: line)
        XCTAssertEqual(game.view.y, y, accuracy: 2, line: line)
    }

    private let still = [SIMD3<Float>](repeating: .zero, count: 40)

    private func turns(_ rotation: SIMD3<Float>, reports: Int) -> [SIMD3<Float>] {
        [.zero] + [SIMD3<Float>](repeating: rotation, count: reports) + still
    }

    func testAQuarterTurnIsAQuarterTurn() throws {
        try play(turns(SIMD3(0, 0, -100), reports: 30)) // 0.9 s to the right
        assertView(90, 0)
        try play(turns(SIMD3(-50, 0, 0), reports: 20)) // 0.6 s down
        assertView(90, -30)
    }

    func testAFlickFasterThanTheGameStillArrives() throws {
        try play(turns(SIMD3(0, 0, 500), reports: 6)) // 90 degrees left in 0.18 s
        assertView(-90, 0)
    }

    func testASlowTurnArrives() throws {
        try play(turns(SIMD3(0, 0, -4), reports: 100)) // 12 degrees in 3 s
        assertView(12, 0)
    }

    func testUnevenReportsArrive() throws {
        try play(turns(SIMD3(0, 0, -100), reports: 30), every: [5, 55, 30, 10, 50])
        assertView(90, 0)
    }

    func testSensitivity() throws {
        map.gyroStickSpeed = 2
        try play(turns(SIMD3(0, 0, -50), reports: 30))
        assertView(90, 0)
    }

    func testAddsToTheThumb() throws {
        // Halfway through the part of the tilt that the game notices.
        try play([SIMD3<Float>](repeating: .zero, count: 20), thumb: SIMD2(0.625, 0))
        assertView(45, 0)
        try play(turns(SIMD3(0, 0, -50), reports: 20).dropLast(40), thumb: SIMD2(0.625, 0))
        assertView(45 + 47 + 30, 0)
    }

    func testOnlyWhileTheButtonIsHeld() throws {
        try play(turns(SIMD3(0, 0, -100), reports: 30), holding: [])
        assertView(0, 0)
        map.gyroButton = ""
        try play(turns(SIMD3(0, 0, -100), reports: 30), holding: [])
        assertView(90, 0)
        map.gyroButton = "zz"
        XCTAssertThrowsError(try GyroStick(map))
    }

    func testAHandThatIsNearlyStillDoesNothing() throws {
        try play([SIMD3<Float>](repeating: SIMD3(0, 0, -1.4), count: 100))
        XCTAssertEqual(game.view, .zero)
    }

    func testTheViewStopsWhenReportsDo() throws {
        try play([.zero, SIMD3(0, 0, -100)], every: [30, 2000])
        assertView(3, 0)
    }

    func testTheViewStopsWhenTheRightJoyConIsGone() throws {
        var gyro = try GyroStick(map)
        _ = gyro.rightStick(state(), now: 0)
        XCTAssertGreaterThan(gyro.rightStick(state(SIMD3(0, 0, -900), report: 1), now: 0.03).x, 0.9)
        var alone = state(SIMD3(0, 0, -900))
        alone.clear(.right)
        XCTAssertEqual(gyro.rightStick(alone, now: 0.04), .zero)
        XCTAssertNil(gyro.movesUntil)
    }

    func testTheReportCarriesTheNewStick() {
        let state = state(thumb: SIMD2(0.5, 0.5))
        let report = [UInt8](XboxReport.encode(state, map: .standard, rightStick: SIMD2(1.2, 0)))
        XCTAssertEqual(Array(report[5..<9]), [0xFF, 0xFF, 0xFF, 0x7F])
        XCTAssertNotEqual(Array(report[5..<9]), Array([UInt8](XboxReport.encode(state, map: .standard))[5..<9]))
    }
}

final class GyroMatchTests: XCTestCase {
    /// Seconds between the stick moving and the player's press.
    private let delay: Float = 0.4

    /// Plays one frame every 30 ms and presses A when `press` says so.
    private func run(
        _ game: Game, stopAfter limit: TimeInterval = 90, press: (_ view: Float, _ time: TimeInterval) -> Bool
    ) throws -> (progress: GyroMatch.Progress, view: Float) {
        var match = try GyroMatch(.standard)
        var game = game
        var seen: [Float] = []
        var now: TimeInterval = 100
        while now < 100 + limit {
            let late = Int(delay / 0.03)
            let view = seen.count > late ? seen[seen.count - late] : 0
            let (pad, tilt, progress) = match.update(state(holding: [.zl, .l], press(view, now - 100) ? .a : []), now: now)
            if progress != .running, progress != .step { return (progress, game.view.x) }
            let bytes = [UInt8](XboxReport.encode(pad, map: .standard, rightStick: tilt))
            XCTAssertEqual(bytes[14] & 0x02, 0, "the game must not see A")
            XCTAssertEqual(UInt16(bytes[9]) | UInt16(bytes[10]) << 8, 1023, "ZL stays held")
            let stick = Float(UInt16(bytes[5]) | UInt16(bytes[6]) << 8) / 65535 * 2 - 1
            game.run(SIMD2(stick, 0), for: 0.03)
            seen.append(game.view.x)
            now += 0.03
        }
        return (.running, game.view.x)
    }

    func testMeasuresTheGame() throws {
        for game in [Game(), Game(deadZone: 0.12, fullTurn: 240), Game(deadZone: 0.3, fullTurn: 90)] {
            var hasStarted = false, hasMoved = false
            var nextPass: Float = 0
            let (progress, _) = try run(game) { view, time in
                if !hasStarted, time > 1 {
                    hasStarted = true
                    return true
                }
                if hasStarted, !hasMoved, view > 0.1 {
                    hasMoved = true
                    nextPass = 200
                    return true
                }
                if hasMoved, view > nextPass {
                    nextPass += 360
                    return true
                }
                return false
            }
            guard case .done(let map) = progress else { return XCTFail("\(progress)") }
            XCTAssertEqual(map.gyroStickStart, game.deadZone, accuracy: 0.03)
            XCTAssertEqual(map.gyroStickFullTurn, game.fullTurn, accuracy: game.fullTurn * 0.03)
            XCTAssertEqual(map.gyroSpeed, KeyMap.standard.gyroSpeed, "other settings stay")
        }
    }

    func testNothingMovesBeforeItStarts() throws {
        let (progress, view) = try run(Game(), stopAfter: 20) { _, _ in false }
        XCTAssertEqual(progress, .running)
        XCTAssertEqual(view, 0)
    }

    func testStopsByItself() throws {
        XCTAssertEqual(try run(Game()) { _, time in time > 1 && time < 1.05 }.progress, .stopped, "nobody saw it move")
        let onlySawItMove = try run(Game()) { _, time in (time > 1 && time < 1.05) || (time > 8 && time < 8.05) }
        XCTAssertEqual(onlySawItMove.progress, .stopped, "nobody counted the passes")
        var match = try GyroMatch(.standard)
        _ = match.update(state(), now: 0)
        XCTAssertEqual(match.update(state(holding: .zl, .b), now: 1).progress, .stopped)
        match = try GyroMatch(.standard)
        _ = match.update(state(), now: 0)
        XCTAssertEqual(match.update(GamepadState(), now: 1).progress, .stopped, "the right Joy-Con is gone")
    }

    func testTheResultSurvivesBeingSaved() throws {
        var map = KeyMap.standard
        map.gyroStickFullTurn = 212
        XCTAssertEqual(try KeyMap.load(from: map.json()), map)
        var old = try XCTUnwrap(JSONSerialization.jsonObject(with: map.json()) as? [String: Any])
        old["gyroStickFullTurn"] = nil
        XCTAssertEqual(try KeyMap.load(from: JSONSerialization.data(withJSONObject: old)).gyroStickFullTurn, 180)
    }
}
