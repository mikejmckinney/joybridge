import XCTest
@testable import JoyConKit

final class GyroStickTests: XCTestCase {
    private var gyro: GyroStick!

    override func setUpWithError() throws { gyro = try GyroStick(.standard) }

    private func state(
        _ rotation: SIMD3<Float>, stick: SIMD2<Float> = .zero, holding buttons: Buttons = .zl
    ) -> GamepadState {
        var state = GamepadState()
        state.apply(JoyConInput(buttons: buttons, stick: .zero, batteryVolts: 4), from: .left)
        state.apply(
            JoyConInput(
                buttons: [], stick: stick, batteryVolts: 4, acceleration: SIMD3(0, 0, 1), rotation: rotation
            ),
            from: .right
        )
        return state
    }

    private func assertStick(_ stick: SIMD2<Float>, _ x: Float, _ y: Float, line: UInt = #line) {
        XCTAssertEqual(stick.x, x, accuracy: 0.01, line: line)
        XCTAssertEqual(stick.y, y, accuracy: 0.01, line: line)
    }

    func testTurningPushesTheStick() {
        assertStick(gyro.rightStick(state(SIMD3(0, 0, -90)), now: 0), 0.56, 0) // right
        assertStick(gyro.rightStick(state(SIMD3(90, 0, 0)), now: 0.03), 0, 0.56) // up
        assertStick(gyro.rightStick(state(SIMD3(0, 0, 400)), now: 0.06), -1, 0) // fast to the left
    }

    func testAddsToTheThumb() {
        // 0.34 is a quarter of the way past the start, and the turn adds half.
        assertStick(gyro.rightStick(state(SIMD3(0, 0, -90), stick: SIMD2(0.34, 0)), now: 0), 0.78, 0)
    }

    func testOnlyWhileTheButtonIsHeld() throws {
        let turning = state(SIMD3(0, 0, -90), stick: SIMD2(0.3, 0.2), holding: [])
        assertStick(gyro.rightStick(turning, now: 0), 0.3, 0.2)

        var map = KeyMap.standard
        map.gyroButton = ""
        gyro = try GyroStick(map)
        assertStick(gyro.rightStick(state(SIMD3(0, 0, -90), holding: []), now: 0), 0.56, 0)
    }

    func testAHandThatIsNearlyStillDoesNothing() {
        assertStick(gyro.rightStick(state(SIMD3(0, 0, -1.4)), now: 0), 0, 0)
        assertStick(gyro.rightStick(state(SIMD3(0, 0, -1.6)), now: 0.03), 0.02, 0)
    }

    func testLetsGoWhenReportsStop() {
        let turning = state(SIMD3(0, 0, -90), stick: SIMD2(0.3, 0))
        XCTAssertGreaterThan(gyro.rightStick(turning, now: 0).x, 0.5)
        XCTAssertGreaterThan(gyro.rightStick(turning, now: 0.09).x, 0.5)
        assertStick(gyro.rightStick(turning, now: 0.1), 0.3, 0)
    }

    func testSettings() throws {
        var map = KeyMap.standard
        map.gyroStickSpeed = 2
        map.gyroStickStart = 0
        gyro = try GyroStick(map)
        assertStick(gyro.rightStick(state(SIMD3(0, 0, -45)), now: 0), 0.5, 0)

        map.gyroButton = "zz"
        XCTAssertThrowsError(try GyroStick(map))
    }

    func testTheReportCarriesTheNewStick() {
        let state = state(.zero, stick: SIMD2(0.5, 0.5))
        let report = [UInt8](XboxReport.encode(state, rightStick: SIMD2(1.2, 0)))
        XCTAssertEqual(Array(report[5..<9]), [0xFF, 0xFF, 0xFF, 0x7F])
        XCTAssertNotEqual(Array(report[5..<9]), Array([UInt8](XboxReport.encode(state))[5..<9]))
    }
}
