import XCTest
@testable import JoyConKit

final class BatteryTests: XCTestCase {
    private var battery = Battery()

    func testReadsTheJoyConsOwnGauge() {
        battery.update(volts: 3.4213)
        // The start of report 0x08 from the recorded right Joy-Con: level 4, not charging.
        battery.update(status: Data([0x2A, 0x10, 0x00, 0x00]))
        XCTAssertEqual(battery.summary, "about 50%")
        battery.update(status: Data([0x2B, 0x27, 0x00, 0x00]))
        XCTAssertEqual(battery.summary, "about 100%", "charging flags are not part of the level")
    }

    func testGuessesFromTheVoltageWithoutTheGauge() {
        // The last two are what a pair in use reported.
        for (volts, summary) in [
            (4.2, "about 100% (4.20 V)"), (4.35, "about 100% (4.35 V)"), (2.8, "about 10% (2.80 V)"),
            (3.64, "about 60% (3.64 V)"), (3.66, "about 60% (3.66 V)"),
        ] {
            battery.update(volts: volts)
            XCTAssertEqual(battery.summary, summary)
            XCTAssertEqual(battery.summary?.contains("about \(battery.percent ?? 0)%"), true)
        }
    }

    func testIgnoresReportsWithoutAReading() {
        XCTAssertNil(battery.summary)
        battery.update(status: Data())
        battery.update(status: Data(count: 63))
        battery.update(status: Data([0x01, 0x3C]))
        XCTAssertNil(battery.level)
    }
}
