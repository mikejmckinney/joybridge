import UserNotifications
import XCTest
@testable import JoyBridge
@testable import JoyConKit

final class LowBatteryTests: XCTestCase {
    private var answer: ((Bool) -> Void)?
    private var status = UNAuthorizationStatus.notDetermined
    private var shown: [String] = []
    private var defaults: UserDefaults!
    private var now: TimeInterval = 0
    private let joyCon = UUID()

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
            defaults: defaults, clock: { [unowned self] in self.now }
        )
    }

    private func check(_ lowBattery: LowBattery, level: Int) {
        lowBattery.check(.left, joyCon: joyCon, Battery(level: level, volts: 3.0, source: .gauge))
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
    }

    func testABatteryThatIsLowWhileMacOSRefusesIsToldOnceAllowed() {
        let lowBattery = lowBattery()
        lowBattery.turn(true)
        answer?(false)
        status = .denied
        for _ in 0..<10 { check(lowBattery, level: 1) }
        XCTAssertEqual(shown, [])
        // Allowed in System Settings while JoyBridge's window is closed.
        status = .authorized
        now = 59
        check(lowBattery, level: 1)
        XCTAssertEqual(shown, [], "looks once a minute")
        now = 60
        for _ in 0..<10 { check(lowBattery, level: 1) }
        XCTAssertEqual(shown, ["Low battery notifications are on", "Left Joy-Con: 20% battery left"])
    }

    func testWarnsAfterARestartWithoutTheWindow() {
        lowBattery().turn(true)
        status = .authorized
        let later = lowBattery()
        check(later, level: 1)
        XCTAssertEqual(shown, ["Left Joy-Con: 20% battery left"])
    }

    func testSeesARechargeWhileItIsOff() {
        let lowBattery = lowBattery()
        lowBattery.turn(true)
        answer?(true)
        check(lowBattery, level: 1)
        lowBattery.turn(false)
        check(lowBattery, level: 9)
        lowBattery.turn(true)
        answer?(true)
        check(lowBattery, level: 1)
        XCTAssertEqual(shown.filter { $0.contains("20%") }.count, 2)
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
        check(later, level: 0)
        XCTAssertEqual(shown, [])
        XCTAssertFalse(lowBattery().isOn)
    }
}
