import XCTest
@testable import JoyConKit

final class BatteryTests: XCTestCase {
    private var battery = Battery()

    func testReadsTheJoyConsOwnGauge() {
        battery.update(volts: 3.4213)
        XCTAssertEqual(battery.summary, "3.42 V")
        // The start of report 0x08 from the recorded right Joy-Con: level 4, not charging.
        battery.update(status: Data([0x2A, 0x10, 0x00, 0x00]))
        XCTAssertEqual(battery.summary, "about 50%")
        battery.update(status: Data([0x2B, 0x27, 0x00, 0x00]))
        XCTAssertEqual(battery.summary, "about 100%", "charging flags are not part of the level")
    }

    func testIgnoresReportsWithoutAReading() {
        XCTAssertNil(battery.summary)
        battery.update(status: Data())
        battery.update(status: Data(count: 63))
        battery.update(status: Data([0x01, 0x3C]))
        XCTAssertNil(battery.level)
    }
}
