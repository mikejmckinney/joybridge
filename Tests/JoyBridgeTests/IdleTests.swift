import XCTest
@testable import JoyBridge
@testable import JoyConKit

/// Runs reports through the gate and the watch, the way the app does.
final class IdleTests: XCTestCase {
    private var idle = IdleWatch()
    private var off = TurnedOff()
    private var gate = InputGate()
    private var map = KeyMap.standard
    private var isGyroOn = false
    private let joyCon = UUID()

    override func setUp() {
        gate = InputGate(approved: [joyCon])
    }

    private func input(
        _ buttons: Buttons = [], stick: SIMD2<Float> = .zero, mouse: (UInt16, UInt16) = (0, 0),
        distance: UInt16 = 100, turning: Float = 0
    ) -> JoyConInput {
        JoyConInput(
            buttons: buttons, stick: stick, batteryVolts: 3.6,
            mouse: MouseSample(x: mouse.0, y: mouse.1, distance: distance), rotation: SIMD3(0, 0, turning)
        )
    }

    private func receive(_ input: JoyConInput, from side: Side, joyCon: UUID, now: TimeInterval) {
        guard let state = gate.receive(input, from: joyCon, side: side, now: now) else { return }
        idle.receive(state, from: side, map: map, isGyroOn: isGyroOn, now: now)
    }

    private typealias Step = (at: TimeInterval, side: Side, input: JoyConInput)

    /// When it runs out, with a limit of 60 seconds and nothing new after `steps`.
    private func end(_ steps: [Step], joyCon: UUID? = nil) -> TimeInterval? {
        idle = IdleWatch()
        var waiting = steps
        var latest: [Side: JoyConInput] = [:]
        for now in stride(from: 0.0, through: 300, by: 1) {
            while let next = waiting.first, next.at <= now {
                latest[next.side] = next.input
                waiting.removeFirst()
            }
            // Reports keep coming whether or not anything changed.
            for (side, input) in latest { receive(input, from: side, joyCon: joyCon ?? self.joyCon, now: now) }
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

    func testAJoyConThatIsNotAllowedDoesNotCount() {
        XCTAssertNil(end([(0, .right, input())], joyCon: UUID()))
        for now in stride(from: 0.0, through: 60, by: 1) {
            receive(input(), from: .left, joyCon: joyCon, now: now)
            receive(input(now.truncatingRemainder(dividingBy: 2) == 0 ? .a : []), from: .right, joyCon: UUID(), now: now)
        }
        XCTAssertTrue(idle.runsOut(after: 60, now: 60), "a stranger's presses keep nothing on")
    }

    func testUsingOneKeepsTheOtherOn() {
        XCTAssertEqual(end([(0, .left, input()), (0, .right, input()), (50, .right, input(.a))]), 110)
    }

    func testAimingByGyroCounts() {
        let aiming: [Step] = [
            (0, .left, input(.zl)), (0, .right, input(distance: 3000, turning: 25)), (200, .right, input(distance: 3000)),
        ]
        isGyroOn = true
        XCTAssertEqual(end(aiming), 259, "ZL is held and the last turn is at 199")
        XCTAssertEqual(end([(0, .left, input()), aiming[1]]), 60, "ZL isn't held")
        map.gyroButton = ""
        XCTAssertEqual(end([aiming[1], aiming[2]]), 259, "it always aims")
        isGyroOn = false
        XCTAssertEqual(end(aiming), 60)
    }

    func testSmallStickMovesCountOutsideTheDeadZone() {
        let nudges = (0...20).map { Step(TimeInterval($0 * 10), .left, input(stick: SIMD2($0 % 2 == 0 ? 0 : 0.15, 0))) }
        map.leftDeadZone = 0
        XCTAssertEqual(end(nudges), 260)
        map.leftDeadZone = 0.2
        XCTAssertEqual(end(nudges), 60)
    }

    func testMovingAsAMouseCountsAcrossTheWrap() {
        XCTAssertEqual(end([(0, .right, input(mouse: (65500, 9))), (40, .right, input(mouse: (120, 9)))]), 100)
        XCTAssertEqual(end([
            (0, .right, input(mouse: (65500, 9), distance: 3000)), (40, .right, input(mouse: (120, 9), distance: 3000)),
        ]), 60, "in the air")
    }

    func testWhatHappensOnATableDoesNotCount() {
        isGyroOn = true
        map.gyroButton = ""
        var steps: [Step] = [(0, .right, input())]
        for second in 1...59 {
            let drift: Float = second % 2 == 0 ? 0.04 : -0.04
            let jitter = UInt16(second % 7), turning = Float(second % 5)
            steps.append((TimeInterval(second), .right, input(stick: SIMD2(drift, 0), mouse: (jitter, 0), turning: turning)))
        }
        XCTAssertEqual(end(steps), 60)
    }

    func testSomethingLyingOnAButtonCountsOnce() {
        XCTAssertEqual(end([(0, .left, input()), (10, .left, input(.zl, stick: SIMD2(1, 0)))]), 70)
    }

    func testAsksOnceAndStopsWhenTheyAreGone() {
        receive(input(), from: .left, joyCon: joyCon, now: 0)
        XCTAssertTrue(idle.runsOut(after: 60, now: 60))
        XCTAssertFalse(idle.runsOut(after: 60, now: 60.25))
        idle.forget(.left)
        XCTAssertFalse(idle.runsOut(after: 60, now: 500))
        receive(input(), from: .left, joyCon: joyCon, now: 1000)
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
