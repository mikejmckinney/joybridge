import UserNotifications
import XCTest
@testable import JoyBridge
@testable import JoyConKit

final class LowBatteryTests: XCTestCase {
    private var answer: ((Bool) -> Void)?
    private var status = UNAuthorizationStatus.notDetermined
    private var shown: [String] = []
    private var defaults: UserDefaults!

    override func setUp() {
        defaults = UserDefaults(suiteName: "LowBatteryTests")
        defaults.removePersistentDomain(forName: "LowBatteryTests")
    }

    private func lowBattery() -> LowBattery {
        LowBattery(
            mac: MacNotifications(
                ask: { [unowned self] in self.answer = $0 }, status: { [unowned self] in $0(self.status) },
                show: { [unowned self] title, _, _ in self.shown.append(title) }
            ),
            defaults: defaults
        )
    }

    func testAllowingItLaterInSystemSettingsIsEnough() {
        let lowBattery = lowBattery()
        lowBattery.turn(true)
        XCTAssertEqual(lowBattery.permission, .asking)
        // A click on the question itself, which opens System Settings.
        answer?(false)
        status = .denied
        lowBattery.refresh()
        XCTAssertEqual(lowBattery.permission, .refused)
        XCTAssertTrue(lowBattery.isOn, "the user still wants them")
        XCTAssertEqual(shown, [])
        status = .authorized
        lowBattery.refresh()
        lowBattery.refresh()
        XCTAssertEqual(lowBattery.permission, .allowed)
        XCTAssertEqual(shown, ["Low battery notifications are on"], "once")
        lowBattery.check(.left, joyCon: UUID(), Battery(level: 1, volts: 3.0, source: .gauge))
        XCTAssertEqual(shown.last, "Left Joy-Con: 20% battery left")
    }

    func testAllowingItRightAwayTellsOnce() {
        let lowBattery = lowBattery()
        lowBattery.turn(true)
        status = .authorized
        lowBattery.refresh()
        answer?(true)
        XCTAssertEqual(shown, ["Low battery notifications are on"])
    }

    func testStaysQuietWhenItWasOnBefore() {
        lowBattery().turn(true)
        status = .authorized
        let later = lowBattery()
        XCTAssertTrue(later.isOn)
        later.refresh()
        XCTAssertEqual(later.permission, .allowed)
        later.turn(false)
        later.refresh()
        later.check(.left, joyCon: UUID(), Battery(level: 0, volts: 2.8, source: .gauge))
        XCTAssertEqual(shown, [])
        XCTAssertFalse(lowBattery().isOn)
    }
}
