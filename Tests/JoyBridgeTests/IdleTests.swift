import XCTest
@testable import JoyBridge
@testable import JoyConKit

final class IdleTests: XCTestCase {
    private var idle = IdleWatch()
    private var off = TurnedOff()
    private let joyCon = UUID()

    private func input(
        _ buttons: Buttons = [], stick: SIMD2<Float> = .zero, mouse: (UInt16, UInt16) = (0, 0), turning: Float = 0
    ) -> JoyConInput {
        JoyConInput(
            buttons: buttons, stick: stick, batteryVolts: 3.6,
            mouse: MouseSample(x: mouse.0, y: mouse.1, distance: 100), rotation: SIMD3(0, 0, turning)
        )
    }

    /// When it runs out, with a limit of 60 seconds and nothing after `inputs`.
    private func end(_ inputs: [(TimeInterval, Side, JoyConInput)]) -> TimeInterval? {
        idle = IdleWatch()
        var waiting = inputs
        var latest: [Side: JoyConInput] = [:]
        for now in stride(from: 0.0, through: 300, by: 1) {
            while let next = waiting.first, next.0 <= now { latest[next.1] = waiting.removeFirst().2 }
            // Reports keep coming whether or not anything changed.
            for (side, input) in latest { idle.receive(input, from: side, now: now) }
            if idle.runsOut(after: 60, now: now) { return now }
        }
        return nil
    }

    func testRunsOutAfterTheLastUse() {
        XCTAssertEqual(end([(0, .left, input())]), 60, "connecting counts")
        XCTAssertEqual(end([(0, .left, input()), (20, .left, input(.zl)), (21, .left, input())]), 81)
        XCTAssertEqual(end([(0, .left, input()), (30, .left, input(stick: SIMD2(0, 0.5)))]), 90)
        XCTAssertNil(end([]), "nothing is connected")
    }

    func testUsingOneKeepsTheOtherOn() {
        XCTAssertEqual(end([(0, .left, input()), (0, .right, input()), (50, .right, input(.a))]), 110)
    }

    func testMovingAsAMouseCountsAcrossTheWrap() {
        XCTAssertEqual(end([(0, .right, input(mouse: (65500, 9))), (40, .right, input(mouse: (120, 9)))]), 100)
    }

    func testWhatHappensOnATableDoesNotCount() {
        var inputs: [(TimeInterval, Side, JoyConInput)] = [(0, .right, input())]
        for second in 1...59 {
            let drift: Float = second % 2 == 0 ? 0.1 : -0.1
            let jitter = UInt16(second % 7), turning = Float(second % 5)
            inputs.append((TimeInterval(second), .right, input(stick: SIMD2(drift, 0), mouse: (jitter, 0), turning: turning)))
        }
        XCTAssertEqual(end(inputs), 60)
    }

    func testSomethingLyingOnAButtonCountsOnce() {
        XCTAssertEqual(end([(0, .left, input()), (10, .left, input(.zl, stick: SIMD2(1, 0)))]), 70)
    }

    func testAsksOnceAndStopsWhenTheyAreGone() {
        idle.receive(input(), from: .left, now: 0)
        XCTAssertTrue(idle.runsOut(after: 60, now: 60))
        XCTAssertFalse(idle.runsOut(after: 60, now: 60.25))
        idle.forget(.left)
        XCTAssertFalse(idle.runsOut(after: 60, now: 500))
        idle.receive(input(), from: .left, now: 1000)
        XCTAssertFalse(idle.runsOut(after: 60, now: 1059))
        XCTAssertTrue(idle.runsOut(after: 60, now: 1060))
    }

    func testAJoyConThatCallsBackAtOnceIsNotAnswered() {
        XCTAssertTrue(off.shouldAnswer(joyCon, isInSync: false, now: 0), "never turned off here")
        off.add(joyCon, now: 10)
        for now in stride(from: 10.1, through: 40, by: 0.1) {
            XCTAssertFalse(off.shouldAnswer(joyCon, isInSync: false, now: now))
        }
        XCTAssertTrue(off.shouldAnswer(UUID(), isInSync: false, now: 40), "another one")
        // Quiet for a while, so this is a button press.
        XCTAssertTrue(off.shouldAnswer(joyCon, isInSync: false, now: 46))
        XCTAssertTrue(off.shouldAnswer(joyCon, isInSync: false, now: 46.1), "until it is turned off again")
    }

    func testSyncIsAlwaysAnswered() {
        off.add(joyCon, now: 10)
        XCTAssertTrue(off.shouldAnswer(joyCon, isInSync: true, now: 10.1))
        XCTAssertTrue(off.shouldAnswer(joyCon, isInSync: false, now: 10.2))
    }

    func testTurningOffSendsTheCommandOfTheConsoleOnce() {
        var now: TimeInterval = 0
        let session = JoyConSession(side: .left, clock: { now }), fake = FakeJoyCon(session)
        session.start()
        let before = fake.received.count
        session.turnOff()
        for _ in 0..<20 { now += 0.25; session.tick() }
        XCTAssertEqual(Array(fake.received.dropFirst(before)), [bytes("06910102000c0000 000000000000000000000000")])
    }

    func testTheStandardLimitIsAChoice() {
        XCTAssertTrue(IdleLimit.choices.contains(IdleLimit.standard))
        XCTAssertEqual(IdleLimit.choices.map(IdleLimit.label).last, "Never")
    }
}
