import XCTest
@testable import JoyConKit

final class BatteryTests: XCTestCase {
    private func percent(at volts: Double) -> Int? {
        var gauge = BatteryGauge()
        gauge.add(volts: volts)
        return gauge.percent
    }

    func testVoltageBecomesAPercentage() {
        XCTAssertEqual(percent(at: 4.45), 100)
        XCTAssertEqual(percent(at: 4.6), 100)
        XCTAssertEqual(percent(at: 4.06), 75)
        XCTAssertEqual(percent(at: 3.85), 50)
        XCTAssertEqual(percent(at: 3.6), 5)
        XCTAssertEqual(percent(at: 3.4), 0)
        XCTAssertEqual(percent(at: 3.0), 0)
    }

    func testNoReadingMeansNoPercentage() {
        XCTAssertNil(BatteryGauge().percent)
        XCTAssertNil(percent(at: 0))
    }

    func testAShortRumbleDoesNotChangeTheReading() {
        var gauge = BatteryGauge()
        gauge.add(volts: 4.03)
        for _ in 0..<60 { gauge.add(volts: 3.85) }
        XCTAssertEqual(gauge.percent, 70)
        XCTAssertEqual(percent(at: 4.03), 70)
    }

    func testTheReadingFollowsTheBattery() {
        var gauge = BatteryGauge()
        gauge.add(volts: 4.2)
        for _ in 0..<10_000 { gauge.add(volts: 3.85) }
        XCTAssertEqual(gauge.percent, 50)
    }
}
