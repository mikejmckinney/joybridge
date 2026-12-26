import XCTest
@testable import JoyConKit

private func profile(_ name: String, apps: [String] = []) -> Profile {
    var profile = Profile(name: name, output: .gamepad, isMouseModeOn: false, isGyroOn: true, keyMap: .standard)
    profile.apps = apps
    return profile
}

final class ProfileAppsTests: XCTestCase {
    func testAnAppBelongsToOneProfile() {
        var list = ProfileList(profile("Desktop"))
        list.add(app: "com.apple.Safari")
        list.addCopy(named: "Halo")
        XCTAssertEqual(list.active.apps, [], "a copy doesn't take the apps along")
        XCTAssertEqual(list.name(for: "com.apple.Safari"), "Desktop")
        list.add(app: "com.apple.Safari")
        list.add(app: "/usr/local/game")
        XCTAssertEqual(list.name(for: "com.apple.Safari"), "Halo")
        XCTAssertEqual(list.active.apps, ["com.apple.Safari", "/usr/local/game"])
        list.remove(app: "com.apple.Safari")
        XCTAssertNil(list.name(for: "com.apple.Safari"))
        XCTAssertNil(list.name(for: "com.apple.finder"))
    }

    func testAFileCannotGiveOneAppToTwo() throws {
        var list = ProfileList(profile("One", apps: ["app"]))
        list.addCopy(named: "Two")
        list.add(app: "other")
        let text = String(decoding: try list.json(), as: UTF8.self).replacingOccurrences(of: "\"other\"", with: "\"app\", \"app\"")
        let loaded = try ProfileList.load(from: Data(text.utf8))
        XCTAssertEqual(loaded.name(for: "app"), "One")
        XCTAssertEqual(loaded.active.apps, [])
    }
}

final class ProfileImportTests: XCTestCase {
    func testComesBackTheSameUnderAFreeName() throws {
        var halo = profile("Halo", apps: ["halo", "chrome"])
        halo.keyMap.buttons["home"] = "command+c"
        halo.gamepad.buttons["zl"] = .lb
        halo.isSwapped = true
        XCTAssertEqual(try Profile.load(from: halo.json()), halo)

        var list = ProfileList(profile("halo", apps: ["chrome"]))
        list.add(try Profile.load(from: halo.json()))
        XCTAssertEqual(list.names, ["halo", "Halo 2"])
        XCTAssertEqual(list.active.apps, ["halo"], "the other profile keeps its app")
        XCTAssertEqual(list.active.keyMap, halo.keyMap)
    }

    func testRefusesWhatItCannotUse() throws {
        var broken = profile("Halo")
        broken.keyMap.buttons["a"] = "spacebar"
        XCTAssertThrowsError(try Profile.load(from: broken.json())) {
            XCTAssertTrue($0.localizedDescription.contains("spacebar"), "\($0)")
        }
        XCTAssertThrowsError(try Profile.load(from: ProfileList(profile("Halo")).json()), "the whole file isn't one profile")
        XCTAssertThrowsError(try Profile.load(from: Data("[]".utf8)))
        var fast = profile("Halo")
        fast.keyMap.mouseSpeed = 1_000_000
        XCTAssertEqual(try Profile.load(from: fast.json()).keyMap.mouseSpeed, KeyMap.mouseSpeeds.upperBound)
    }
}

final class BatteryWatchTests: XCTestCase {
    private let joyCon = UUID()

    /// - Parameter level: from the gauge, 0 to 9.
    private func battery(_ level: UInt8, volts: Double = 3.2) -> Battery {
        var battery = Battery()
        battery.update(volts: volts)
        battery.update(status: Data([0x2A, level << 2 | 1]))
        return battery
    }

    func testTellsEachStepOnce() {
        var watch = BatteryWatch()
        let warnings = [3, 2, 1, 1, 2, 1, 0, 0, 1].map { watch.warning(for: joyCon, battery($0)) }
        XCTAssertEqual(warnings, [nil, nil, 20, nil, nil, nil, 10, nil, nil])
        XCTAssertNil(watch.warning(for: joyCon, battery(9)))
        XCTAssertEqual(watch.warning(for: joyCon, battery(1)), 20, "charged since")
        XCTAssertEqual(watch.warning(for: UUID(), battery(1)), 20, "another Joy-Con")
    }

    func testNeverTrustsAGuess() {
        var watch = BatteryWatch(), guess = Battery()
        guess.update(volts: 3.0)
        XCTAssertEqual(guess.percent, 10)
        XCTAssertNil(watch.warning(for: joyCon, guess))
        XCTAssertNil(watch.warning(for: joyCon, battery(0, volts: 3.9)), "the gauge can't be right")
    }
}
