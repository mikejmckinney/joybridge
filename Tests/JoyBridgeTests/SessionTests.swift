import XCTest
@testable import JoyConKit

final class SessionTests: XCTestCase {
    private var now: TimeInterval = 0

    private func session(_ side: Side = .right) -> JoyConSession {
        JoyConSession(side: side, clock: { [unowned self] in self.now })
    }

    func testSetupCommands() {
        let session = session()
        let joyCon = FakeJoyCon(session)
        session.start()

        XCTAssertTrue(session.isReady)
        XCTAssertEqual(joyCon.received, [
            "0291010400080000 407e000080300100",
            "0291010400080000 407e000040c01f00",
            "0291010400080000 407e000040300100",
            "0291010400080000 407e000000300100",
            "0291010400080000 407e000040b01f00",
            "0c91010200040000 37000000",
            "0a91010800140000 01ffffffffffffffff350046 0000000000000000",
            "0c91010400040000 37000000",
            "0991010700080000 0100000000000000",
            "0a91010200040000 03000000",
        ].map(bytes))
    }

    func testInputWithoutAVoltageIsStillInput() {
        let session = session()
        let joyCon = FakeJoyCon(session)
        session.start()
        XCTAssertFalse(session.hasInput)
        for _ in 0..<40 { XCTAssertNotNil(session.receiveInput(report(millivolts: 0))) }
        XCTAssertTrue(session.hasInput)
        XCTAssertNil(session.battery)
        _ = joyCon
    }

    func testReadsTheColorsItWasMadeIn() throws {
        let session = session()
        let joyCon = FakeJoyCon(session)
        session.start()
        let colors = try XCTUnwrap(session.colors)
        XCTAssertEqual(colors.body, .init(red: 0x32, green: 0x31, blue: 0x30))
        XCTAssertEqual(colors.accent, .init(red: 0xFF, green: 0x5F, blue: 0x53))
        _ = joyCon
    }

    func testStartsWithoutColors() {
        let session = session()
        let joyCon = FakeJoyCon(session)
        joyCon.identity = "0201010410780000 4000000000300100" + String(repeating: "ff", count: 64)
        session.start()
        XCTAssertTrue(session.isReady)
        XCTAssertNil(session.colors)
    }

    func testLightsFollowThePlayer() {
        let session = session()
        let joyCon = FakeJoyCon(session)
        session.lights = 0b1100
        XCTAssertEqual(joyCon.received, [], "nothing to say before it is connected")
        session.start()
        XCTAssertTrue(joyCon.received.contains(Command.setPlayerLEDs(0b1100).bytes))
        session.lights = 0b0001
        XCTAssertEqual(joyCon.received.last, Command.setPlayerLEDs(0b0001).bytes)
        let count = joyCon.received.count
        session.lights = 0b0001
        XCTAssertEqual(joyCon.received.count, count)
    }

    func testStickUsesTheJoyConsOwnCalibration() throws {
        let session = session()
        let joyCon = FakeJoyCon(session)
        session.start()

        let rest = try XCTUnwrap(session.receiveInput(report()))
        XCTAssertEqual(rest.stick.x, 0, accuracy: 0.01)
        XCTAssertEqual(rest.stick.y, 0, accuracy: 0.01)
        XCTAssertEqual(rest.batteryVolts, 4.06, accuracy: 0.001)

        // Neutral 2068, 2089 plus the captured travel of 1187, 1179.
        let upRight = try XCTUnwrap(session.receiveInput(report(right: "b74ccc")))
        XCTAssertEqual(upRight.stick, SIMD2(1, 1))
        _ = joyCon
    }

    func testUserCalibrationReplacesTheFactoryOne() throws {
        let session = session()
        let joyCon = FakeJoyCon(session)
        // Neutral 2000, 2000 with 1000 of travel each way.
        joyCon.userCalibration = "0201010410780000 4000000040c01f00 b2a1 d0077d e8833e e8833e"
            + String(repeating: "ff", count: 53)
        session.start()

        let half = try XCTUnwrap(session.receiveInput(report(right: "c4097d")))
        XCTAssertEqual(half.stick.x, 0.5, accuracy: 0.001)
        XCTAssertEqual(half.stick.y, 0, accuracy: 0.001)
    }

    func testSensorsAreDecoded() throws {
        let session = session()
        let joyCon = FakeJoyCon(session)
        session.start()
        // 1 g up, and 1000 degrees per second around z, before the bias.
        let input = try XCTUnwrap(session.receiveInput(report(
            mouse: "0100 ffff 0000 1400", motion: "0000 0000 0010 0000 0000 0040"
        )))
        XCTAssertEqual(input.mouse, MouseSample(x: 1, y: 65535, distance: 20))
        XCTAssertEqual(input.acceleration.z, 1, accuracy: 0.001)
        // The recorded Joy-Con's own bias is -0.56, -0.74 and 0.09.
        XCTAssertEqual(input.rotation.x, 0.558, accuracy: 0.001)
        XCTAssertEqual(input.rotation.y, 0.735, accuracy: 0.001)
        XCTAssertEqual(input.rotation.z, 999.94, accuracy: 0.05)
        _ = joyCon
    }

    func testInputIsIgnoredBeforeSetup() {
        XCTAssertNil(session().receiveInput(report(buttons: .a)))
    }

    func testUnansweredCommandIsResentThenSetupFails() {
        let session = session()
        let joyCon = FakeJoyCon(session)
        joyCon.isSilent = true
        var failures = 0
        session.onFailure = { failures += 1 }

        session.start()
        XCTAssertEqual(joyCon.received.count, 1)
        session.tick()
        XCTAssertEqual(joyCon.received.count, 1, "resent before the timeout")

        for _ in 0..<24 { now += 1; session.tick() }
        XCTAssertEqual(joyCon.received.count, 24, "three tries for each of eight commands")
        XCTAssertEqual(failures, 1)
        XCTAssertFalse(session.isReady)
    }

    func testStalledInputIsNoticed() {
        let session = session()
        let joyCon = FakeJoyCon(session)
        XCTAssertFalse(session.hasStalled, "nothing is expected before setup")
        session.start()
        now = 4
        XCTAssertNotNil(session.receiveInput(report()))
        now = 8.9
        XCTAssertFalse(session.hasStalled)
        XCTAssertNil(session.receiveInput(Data([1, 2, 3])), "too short to be a report")
        now = 9
        XCTAssertTrue(session.hasStalled)
        _ = joyCon
    }

    func testLateReplyDoesNotAnswerTheNextRead() {
        let session = session()
        let joyCon = FakeJoyCon(session)
        joyCon.isSilent = true
        session.start()
        let late = Data(bytes(FakeJoyCon.factoryCalibration))
        session.receiveResponse(late)
        session.receiveResponse(late)
        XCTAssertEqual(joyCon.received.count, 2, "the second copy must not complete the user calibration read")
    }

    func testRememberSendsTheCapturedPairingSteps() throws {
        let session = session()
        let joyCon = FakeJoyCon(session)
        session.start()
        let setupCount = joyCon.received.count

        var result: Bool?
        session.remember(
            host: try XCTUnwrap(BluetoothAddress("66-55-44-33-22-11")),
            key: bytes("08065a60e902e4e102029e3fa39a78d1"),
            challenge: bytes("934e580f163aeecfb575fc9136b22fbb")
        ) { result = $0 }

        XCTAssertEqual(result, true)
        XCTAssertEqual(Array(joyCon.received[setupCount...]), [
            "15910101000e0000 0002 112233445566 102233445566",
            "1591010400110000 00 08065a60e902e4e102029e3fa39a78d1",
            "1591010200110000 00 934e580f163aeecfb575fc9136b22fbb",
            "1591010300010000 00",
            "0391010700160000 102233445566 c12780671afd29b800e1ddc519b4f054",
            "0391010900000000",
        ].map(bytes))
    }

    func testRememberStopsAtTheFirstMissingReply() throws {
        let session = session()
        let joyCon = FakeJoyCon(session)
        session.start()
        joyCon.isSilent = true
        var result: Bool?
        session.remember(host: try XCTUnwrap(BluetoothAddress("66:55:44:33:22:11"))) { result = $0 }
        for _ in 0..<3 { now += 1; session.tick() }

        XCTAssertEqual(result, false)
        XCTAssertFalse(joyCon.received.contains(Command.storePairingInfo.bytes))
    }

    func testDisconnectDuringRememberReportsFailure() throws {
        let session = session()
        let joyCon = FakeJoyCon(session)
        session.start()
        joyCon.isSilent = true
        var result: Bool?
        session.remember(host: try XCTUnwrap(BluetoothAddress("66:55:44:33:22:11"))) { result = $0 }
        XCTAssertNil(result)
        session.cancel()
        XCTAssertEqual(result, false)
    }
}

final class AdvertisementTests: XCTestCase {
    private let mac = BluetoothAddress("66:55:44:33:22:11")

    private func advertisement(product: String, host: String) -> Advertisement? {
        Advertisement(manufacturerData: Data(bytes("5305 0100037e05 \(product) 000100 \(host) 0f00000000000000")))
    }

    func testSyncModeConnects() throws {
        let right = try XCTUnwrap(advertisement(product: "6620", host: "000000000000"))
        XCTAssertEqual(right.side, .right)
        XCTAssertTrue(right.isMeant(for: mac))
        XCTAssertTrue(right.isMeant(for: nil))
        XCTAssertEqual(advertisement(product: "6720", host: "000000000000")?.side, .left)
    }

    func testJoyConCallingItsConsoleIsLeftAlone() throws {
        let calling = try XCTUnwrap(advertisement(product: "6620", host: "aabbccddeeff"))
        XCTAssertFalse(calling.isMeant(for: mac))
        XCTAssertFalse(calling.isMeant(for: nil))
    }

    func testJoyConCallingThisMacConnects() throws {
        let calling = try XCTUnwrap(advertisement(product: "6620", host: "112233445566"))
        XCTAssertTrue(calling.isMeant(for: mac))
    }

    func testOtherDevicesAreIgnored() {
        XCTAssertNil(advertisement(product: "6920", host: "000000000000"), "Pro Controller 2")
        XCTAssertNil(Advertisement(manufacturerData: Data(bytes("4c0010064b1d50"))))
    }
}
