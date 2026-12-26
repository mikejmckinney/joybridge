import XCTest
@testable import JoyConKit

final class BatteryTests: XCTestCase {
    private var meter = BatteryMeter()

    private func add(_ volts: Double, times: Int = 40) {
        for _ in 0..<times { meter.add(volts: volts) }
    }

    /// Makes a session that has read the Joy-Con's own scale.
    private func session(_ change: (FakeJoyCon) -> Void = { _ in }) -> (JoyConSession, FakeJoyCon) {
        let session = JoyConSession(side: .right), joyCon = FakeJoyCon(session)
        change(joyCon)
        session.start()
        return (session, joyCon)
    }

    func testEachStepOfTheScaleIsATenth() {
        let scale = BatteryScale.published
        XCTAssertEqual([4.2, 3.74, 3.73, 3.5, 3.3, 3.22, 3.18, 3.1, 3.065, 3.0, 2.8, 2.5].map { Int(scale.position(at: $0)) }, [9, 9, 8, 7, 6, 5, 4, 3, 2, 1, 0, 0])
    }

    func testAPairThatTheConsoleShowsAsFullIsNearlyFull() {
        for volts in [3.64, 3.66] {
            meter = BatteryMeter()
            add(volts)
            XCTAssertEqual(meter.battery?.summary, "about 90% (\(volts) V)")
            XCTAssertEqual(meter.battery?.source, .guess)
        }
    }

    func testShowsTheGaugeAndThenFollowsTheVoltage() {
        // The start of report 0x08 from the recorded right Joy-Con: level 4, not charging.
        XCTAssertTrue(meter.add(status: Data([0x2A, 0x10, 0x00, 0x00])))
        XCTAssertEqual(meter.battery?.summary, "50%")
        // One step more than the scale says at this voltage.
        add(3.12, times: 299)
        XCTAssertNil(meter.comparison)
        add(3.12, times: 1)
        XCTAssertEqual(meter.battery?.summary, "50%")
        XCTAssertEqual(meter.comparison, "gauge 4 of 9, 3.120 V, which is level 3 on the published scale")
        add(3.0, times: 5000)
        XCTAssertEqual(meter.battery?.summary, "about 20% (3.00 V)", "no longer what the gauge said")
        XCTAssertEqual(meter.battery?.source, .tracked)
        XCTAssertTrue(meter.add(status: Data([0x2B, 0x27, 0x00, 0x00])))
        XCTAssertEqual(meter.battery?.summary, "100%", "charging flags are not part of the level")
    }

    func testReachesBothEndsWhereverTheGaugeWas() {
        // The scale says level 8 at 3.65 V.
        for (gauge, levels) in [(UInt8(9), [9, 1, 0, 0, 9]), (8, [8, 1, 0, 0, 9]), (4, [4, 0, 0, 0, 9])] {
            meter = BatteryMeter()
            XCTAssertTrue(meter.add(status: Data([0x2A, gauge << 2])))
            let shown = [3.65, 3.0, 2.75, 2.6, 4.19].map { volts in
                add(volts, times: 10_000)
                return meter.battery?.level
            }
            XCTAssertEqual(shown, levels, "gauge \(gauge)")
        }
    }

    func testLowReadingsAtConnectDoNotRaiseTheLevelLater() {
        XCTAssertTrue(meter.add(status: Data([0x2A, 8 << 2])))
        add(3.4, times: 30)
        add(3.65, times: 5000)
        XCTAssertEqual(meter.battery?.summary, "90%")
    }

    func testAShortSagChangesNothing() {
        add(3.66, times: 2000)
        add(3.3, times: 60)
        XCTAssertEqual(meter.battery?.level, 8)
    }

    func testDoesNotFlickerAtAnEdge() {
        add(3.545, times: 2000)
        let level = meter.battery?.level
        for volts in [3.535, 3.545, 3.532, 3.548] {
            add(volts, times: 3000)
            XCTAssertEqual(meter.battery?.level, level)
        }
        add(3.5, times: 5000)
        XCTAssertEqual(meter.battery?.level, 7)
    }

    func testWaitsForSomethingToGoBy() {
        XCTAssertNil(meter.battery)
        add(3.0, times: 5)
        XCTAssertNil(meter.battery, "the first reports come while the Joy-Con shakes")
        for report in [[], [UInt8](repeating: 0, count: 63), [0x01, 0x3C]] {
            XCTAssertFalse(meter.add(status: Data(report)))
        }
        XCTAssertNil(meter.gauge)
    }

    func testReadsTheScaleStoredInTheJoyCon() {
        let (session, joyCon) = session {
            // The first three steps are lower than in the published one.
            $0.batteryScale = FakeJoyCon.batteryScale.replacingOccurrences(of: "990ed40d4c0d", with: "a00ed80c d70c")
        }
        XCTAssertEqual(joyCon.received.filter { $0[0] == 0x02 }.count, 5)
        XCTAssertNil(session.battery)
        XCTAssertFalse(session.hasInput)
        for _ in 0..<40 { _ = session.receiveInput(report(millivolts: 3300)) }
        XCTAssertTrue(session.hasInput)
        XCTAssertEqual(session.battery?.summary, "about 90% (3.30 V)")
        XCTAssertEqual(session.battery?.source, .scale)
        XCTAssertTrue(session.receiveStatus(Data([0x01, 0x24])))
        XCTAssertEqual(session.battery?.summary, "100%")
    }

    func testDoesNotTakeAnythingElseForAScale() {
        for other in [
            String(repeating: "ff", count: 20), String(repeating: "00", count: 20),
            "aa0a aa0b f70b fd0b 660c 900c d50c 4c0d d40d 990e", String(repeating: "990e", count: 10),
        ] {
            let (session, _) = session {
                $0.batteryScale = "0201010410780000 4000000040b01f00" + String(repeating: "ff", count: 10) + other
                    + String(repeating: "ff", count: 34)
            }
            for _ in 0..<40 { _ = session.receiveInput(report(millivolts: 3640)) }
            XCTAssertEqual(session.battery?.source, .guess, other)
            XCTAssertEqual(session.battery?.level, 8)
        }
    }
}
